#include "WowOnlineRules.h"

#include "WowJson.h"
#include "WowRules.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>

namespace Wow::Online
{

namespace
{

// The text's characters with Arabic-Indic and Persian digits as Latin ones; other letters outside
// ASCII become '?' (nothing here may hold them).
std::string AsLatin(const std::string& Utf8)
{
	std::string Out;
	for (std::size_t I = 0; I < Utf8.size(); ++I)
	{
		const unsigned char C = static_cast<unsigned char>(Utf8[I]);
		if (C < 0x80)
		{
			Out += Utf8[I];
			continue;
		}
		const unsigned char D = I + 1 < Utf8.size() ? static_cast<unsigned char>(Utf8[I + 1]) : 0;
		// U+0660..0669 (D9 A0..A9), U+06F0..06F9 (DB B0..B9).
		if (C == 0xD9 && D >= 0xA0 && D <= 0xA9)
		{
			Out += static_cast<char>('0' + (D - 0xA0));
			++I;
			continue;
		}
		if (C == 0xDB && D >= 0xB0 && D <= 0xB9)
		{
			Out += static_cast<char>('0' + (D - 0xB0));
			++I;
			continue;
		}
		// The marks a right-to-left keyboard leaves about (U+200E, U+200F, U+061C) are nothing.
		const unsigned char E = I + 2 < Utf8.size() ? static_cast<unsigned char>(Utf8[I + 2]) : 0;
		if ((C == 0xE2 && D == 0x80 && (E == 0x8E || E == 0x8F)))
		{
			I += 2;
			continue;
		}
		if (C == 0xD8 && D == 0x9C)
		{
			++I;
			continue;
		}
		Out += '?';
		while (I + 1 < Utf8.size() && (static_cast<unsigned char>(Utf8[I + 1]) & 0xC0) == 0x80)
		{
			++I;
		}
	}
	return Out;
}

bool IsWord(const std::string& S, std::size_t Most, bool bEmpty = false)
{
	if (S.empty())
	{
		return bEmpty;
	}
	return S.size() <= Most && std::all_of(S.begin(), S.end(), [](char C) {
		return (C >= 'a' && C <= 'z') || (C >= 'A' && C <= 'Z') || (C >= '0' && C <= '9') || C == '_' || C == '.' || C == '-' || C == '+';
	});
}

std::string Quoted(const std::string& S)
{
	std::string Out = "\"";
	for (const char C : S)
	{
		if (C == '"' || C == '\\')
		{
			Out += '\\';
			Out += C;
		}
		else if (static_cast<unsigned char>(C) >= 0x20)
		{
			Out += C;
		}
	}
	return Out + "\"";
}

std::string Member(const char* Key, const std::string& V) { return std::string(",\"") + Key + "\":" + Quoted(V); }
std::string Member(const char* Key, int V) { return std::string(",\"") + Key + "\":" + std::to_string(V); }

std::string Word(const char* Kind) { return std::string("{\"wow\":1,\"k\":\"") + Kind + "\""; }

bool ReadWord(const std::string& Text, Json::Value& Out)
{
	return Text.size() <= WordMost && !Text.empty() && Text[0] == '{' && Json::Parse(Text, Out) && Out["wow"].Int() == 1;
}

bool ReadInt(const Json::Value& V, int Lo, int Hi, int& Out)
{
	if (V.K != Json::Value::Kind::Number || !(V.N >= Lo && V.N <= Hi) || V.N != std::floor(V.N))
	{
		return false;
	}
	Out = static_cast<int>(V.N);
	return true;
}

bool ReadMate(const Json::Value& V, Mate& Out)
{
	Out.Id = V["i"].Str();
	Out.Name = CleanName(V["n"].Str());
	return IsWord(Out.Id, 40) && !Out.Name.empty() && HandNamed(V["h"].Str(), Out.Kind);
}

std::string MateText(const Mate& M)
{
	return "{\"i\":" + Quoted(M.Id) + Member("n", M.Name) + Member("h", HandKey(M.Kind)) + "}";
}

} // namespace

// ---- Names and codes ---------------------------------------------------------------------

std::string CleanName(const std::string& Utf8)
{
	const std::string N = NameRules::Normalize(Utf8);
	return NameRules::Validate(N).empty() ? N : std::string();
}

std::string NewCode(uint64_t Random)
{
	std::string Out;
	for (int I = 0; I < CodeLength; ++I)
	{
		Out += static_cast<char>('2' + static_cast<int>(Random % 8));
		Random /= 8;
	}
	return Out;
}

std::string CleanCode(const std::string& Utf8)
{
	if (Utf8.size() > 64)
	{
		return "";
	}
	const std::string Letters = CodeLetters;
	std::string Out;
	for (char C : AsLatin(Utf8))
	{
		if (C == ' ' || C == '-' || C == '\t')
		{
			continue;
		}
		if (C >= 'a' && C <= 'z')
		{
			C = static_cast<char>(C - 'a' + 'A');
		}
		if (Letters.find(C) == std::string::npos)
		{
			return "";
		}
		Out += C;
	}
	return static_cast<int>(Out.size()) == CodeLength ? Out : std::string();
}

bool ReadAddress(const std::string& Utf8, std::string& Host, int& Port)
{
	Host.clear();
	Port = DefaultPort;
	std::string T = AsLatin(Utf8);
	T.erase(std::remove_if(T.begin(), T.end(), [](char C) { return C == ' ' || C == '\t'; }), T.end());
	const std::size_t Colon = T.find(':');
	if (Colon != std::string::npos)
	{
		const std::string P = T.substr(Colon + 1);
		if (P.empty() || P.size() > 5 || !std::all_of(P.begin(), P.end(), [](char C) { return C >= '0' && C <= '9'; }))
		{
			return false;
		}
		Port = std::atoi(P.c_str());
		if (Port < 1 || Port > 65535)
		{
			return false;
		}
		T = T.substr(0, Colon);
	}
	if (T.empty() || T.size() > 253 || T.front() == '.' || T.back() == '.' || T.front() == '-' || T.find("..") != std::string::npos ||
		!std::all_of(T.begin(), T.end(), [](char C) {
			return (C >= 'a' && C <= 'z') || (C >= 'A' && C <= 'Z') || (C >= '0' && C <= '9') || C == '.' || C == '-';
		}))
	{
		return false;
	}
	// All digits and dots: four numbers up to 255, or it is a slip of the finger.
	if (std::all_of(T.begin(), T.end(), [](char C) { return C == '.' || (C >= '0' && C <= '9'); }))
	{
		int A = 0, B = 0, C = 0, D = 0;
		char Rest = 0;
		if (std::sscanf(T.c_str(), "%3d.%3d.%3d.%3d%c", &A, &B, &C, &D, &Rest) != 4 || A > 255 || B > 255 || C > 255 || D > 255)
		{
			return false;
		}
	}
	Host = T;
	return true;
}

// ---- Kinds of control --------------------------------------------------------------------

const char* HandKey(Hand H)
{
	return H == Hand::Touch ? "touch" : (H == Hand::Pad ? "pad" : "mouse");
}

bool HandNamed(const std::string& Key, Hand& Out)
{
	for (const Hand H : {Hand::Touch, Hand::Pad, Hand::Mouse})
	{
		if (Key == HandKey(H))
		{
			Out = H;
			return true;
		}
	}
	return false;
}

void HandWatch::Turned(double Degrees, double Seconds, double Now)
{
	if (bMouseSeen || !(Seconds > 0.0) || !(std::fabs(Degrees) / Seconds > ThumbTurn))
	{
		return;
	}
	if (Turns == 0 || Now - Since > Window)
	{
		Turns = 0;
		Since = Now;
	}
	bMouseSeen = ++Turns >= TurnsToTell;
}

void Pool::Came(Hand H)
{
	if (!bSet)
	{
		bSet = true;
		Kind = H;
	}
}

std::string Pool::Key() const
{
	return bMixed ? "any" : (bSet ? HandKey(Kind) : "");
}

// ---- How good a line is ------------------------------------------------------------------

int Bars(const Line& L)
{
	struct Step
	{
		double Ping, Jitter, Loss;
	};
	static constexpr std::array<Step, 3> Steps{{{80.0, 15.0, 0.01}, {130.0, 30.0, 0.03}, {220.0, 60.0, 0.08}}};
	int Out = 4;
	for (const Step& S : Steps)
	{
		if (L.PingMs <= S.Ping && L.JitterMs <= S.Jitter && L.Loss <= S.Loss)
		{
			return Out;
		}
		--Out;
	}
	return Out;
}

void PingMeter::Add(double Ms)
{
	if (!(Ms >= 0.0) || Ms > 10000.0)
	{
		return;
	}
	if (N == 0)
	{
		Smooth = Ms;
	}
	else
	{
		Smooth += (Ms - Smooth) / 8.0;
		Spread += (std::fabs(Ms - Last) - Spread) / 16.0;
	}
	Last = Ms;
	++N;
}

int BestRegion(const std::vector<double>& PingsMs)
{
	int Best = -1;
	for (int I = 0; I < static_cast<int>(PingsMs.size()); ++I)
	{
		const double P = PingsMs[static_cast<std::size_t>(I)];
		if (P >= 0.0 && (Best < 0 || P + 5.0 < PingsMs[static_cast<std::size_t>(Best)]))
		{
			Best = I;
		}
	}
	return Best;
}

// ---- Shots judged in the past ------------------------------------------------------------

double RewindTo(double Asked, double Now, double Ping, double DrawnBehind)
{
	const double Own = std::max(0.0, Ping) + std::max(0.0, DrawnBehind) + RewindSlack;
	const double Oldest = Now - std::min(MaxRewind, Own);
	return std::isfinite(Asked) ? Math::Clamp(Asked, Oldest, Now) : Now;
}

// ---- Asking too often --------------------------------------------------------------------

bool Bucket::Take(double Now, double Cost)
{
	if (At >= 0.0 && Now > At)
	{
		Have = std::min(Most, Have + (Now - At) * PerSecond);
	}
	At = Now;
	if (Have < Cost)
	{
		return false;
	}
	Have -= Cost;
	return true;
}

// ---- Seats -------------------------------------------------------------------------------

bool SameSecret(const std::string& A, const std::string& B)
{
	unsigned Differs = A.size() == B.size() ? 0u : 1u;
	for (std::size_t I = 0; I < B.size(); ++I)
	{
		Differs |= static_cast<unsigned>(static_cast<unsigned char>(I < A.size() ? A[I] : 0) ^ static_cast<unsigned char>(B[I]));
	}
	return Differs == 0u;
}

uint32_t Seats::Give(int Player, const std::string& Secret, uint64_t Random)
{
	Free(Player);
	uint32_t Number = 0;
	while (Number == 0 || ByNumber.count(Number) != 0)
	{
		Random = Math::Mix(Random);
		Number = static_cast<uint32_t>(Random >> 33);  // (31 bits: a whole number in every language)
	}
	Seat S;
	S.Player = Player;
	S.Secret = Secret;
	ByNumber[Number] = S;
	return Number;
}

void Seats::Left(int Player, double Now)
{
	for (auto& [Number, S] : ByNumber)
	{
		if (S.Player == Player && !S.bAway)
		{
			S.bAway = true;
			S.AwaySince = Now;
		}
	}
}

void Seats::Free(int Player)
{
	for (auto It = ByNumber.begin(); It != ByNumber.end();)
	{
		It = It->second.Player == Player ? ByNumber.erase(It) : std::next(It);
	}
}

bool Seats::Waits(uint32_t Number, double Now) const
{
	const auto It = ByNumber.find(Number);
	return It != ByNumber.end() && It->second.bAway && Now - It->second.AwaySince <= KeepFor;
}

bool Seats::Has(uint32_t Number, double Now) const
{
	const auto It = ByNumber.find(Number);
	return It != ByNumber.end() && (!It->second.bAway || Waits(Number, Now));
}

int Seats::Claim(uint32_t Number, const std::string& Secret, double Now)
{
	const auto It = ByNumber.find(Number);
	if (It == ByNumber.end() || !Has(Number, Now) || It->second.Secret.empty() || !SameSecret(It->second.Secret, Secret))
	{
		return 0;
	}
	It->second.bAway = false;
	return It->second.Player;
}

std::vector<int> Seats::Expired(double Now)
{
	std::vector<int> Out;
	for (auto It = ByNumber.begin(); It != ByNumber.end();)
	{
		if (It->second.bAway && Now - It->second.AwaySince > KeepFor)
		{
			Out.push_back(It->second.Player);
			It = ByNumber.erase(It);
			continue;
		}
		++It;
	}
	return Out;
}

int Seats::Waiting(double Now) const
{
	int N = 0;
	for (const auto& [Number, S] : ByNumber)
	{
		N += Waits(Number, Now) ? 1 : 0;
	}
	return N;
}

bool Seats::IsAway(int Player) const
{
	return std::any_of(ByNumber.begin(), ByNumber.end(), [Player](const auto& P) { return P.second.Player == Player && P.second.bAway; });
}

int TeamFor(const std::string& Squad, const std::map<int, std::string>& SquadOf, const std::map<int, int>& TeamOf, int TeamSize)
{
	if (Squad.empty())
	{
		return -1;
	}
	std::map<int, int> Friends;
	std::map<int, int> People;
	for (const auto& [Id, Team] : TeamOf)
	{
		People[Team] += Id > 0 ? 1 : 0;
		const auto It = SquadOf.find(Id);
		Friends[Team] += It != SquadOf.end() && It->second == Squad ? 1 : 0;
	}
	int Best = -1;
	for (const auto& [Team, N] : Friends)
	{
		if (N > 0 && People[Team] < TeamSize && (Best < 0 || N > Friends[Best]))
		{
			Best = Team;
		}
	}
	return Best;
}

// ---- Rooms on a local network --------------------------------------------------------------

std::string RoomWord(const Room& R)
{
	return Word("room") + Member("i", R.Id) + Member("n", R.Name) + Member("m", R.Mode) + Member("c", R.City) + Member("v", R.Version) +
		Member("h", R.PoolKey) + Member("l", R.Lock) + Member("p", R.Players) + Member("s", R.Size) + Member("o", R.Port) + "}";
}

bool ReadRoom(const std::string& Text, Room& Out)
{
	Json::Value V;
	if (!ReadWord(Text, V) || V["k"].Str() != "room")
	{
		return false;
	}
	Out = Room();
	Out.Id = V["i"].Str();
	Out.Name = CleanName(V["n"].Str());
	Out.Mode = V["m"].Str();
	Out.City = V["c"].Str();
	Out.Version = V["v"].Str();
	Out.PoolKey = V["h"].Str();
	Out.Lock = V["l"].Str();
	Hand H = Hand::Mouse;
	return IsWord(Out.Id, 40) && !Out.Name.empty() && IsWord(Out.Mode, 24) && IsWord(Out.City, 40) && IsWord(Out.Version, 32) &&
		(Out.PoolKey.empty() || Out.PoolKey == "any" || HandNamed(Out.PoolKey, H)) && IsWord(Out.Lock, 20, true) &&
		ReadInt(V["p"], 0, 200, Out.Players) && ReadInt(V["s"], 1, 200, Out.Size) && ReadInt(V["o"], 1, 65535, Out.Port);
}

std::string CodeLock(const std::string& Code, const std::string& RoomId)
{
	uint64_t H = Math::HashString(Code + "/" + RoomId);
	for (int I = 0; I < 1000; ++I)
	{
		H = Math::Mix(H);
	}
	char Buf[20];
	std::snprintf(Buf, sizeof(Buf), "%016llx", static_cast<unsigned long long>(H));
	return Buf;
}

bool RoomList::Hear(const Room& R, double Now)
{
	for (Room& Have : Rooms)
	{
		if (Have.Id == R.Id)
		{
			// The same hosting heard by another of the machine's addresses keeps the first.
			const std::string From = Have.From;
			const bool bChanged = Have.Players != R.Players || Have.Size != R.Size || Have.Mode != R.Mode || Have.City != R.City || Have.Name != R.Name ||
				Have.PoolKey != R.PoolKey;
			Have = R;
			Have.From = From;
			Have.Seen = Now;
			return bChanged;
		}
	}
	if (static_cast<int>(Rooms.size()) >= RoomsMost)
	{
		return false;
	}
	Rooms.push_back(R);
	Rooms.back().Seen = Now;
	return true;
}

bool RoomList::Forget(double Now)
{
	const std::size_t Before = Rooms.size();
	Rooms.erase(std::remove_if(Rooms.begin(), Rooms.end(), [Now](const Room& R) { return Now - R.Seen > WordForget; }), Rooms.end());
	return Rooms.size() != Before;
}

const Room* RoomList::ByCode(const std::string& Code) const
{
	for (const Room& R : Rooms)
	{
		if (!R.Lock.empty() && !Code.empty() && R.Lock == CodeLock(Code, R.Id))
		{
			return &R;
		}
	}
	return nullptr;
}

const Room* RoomFor(const std::vector<Room>& Rooms, const Want& W)
{
	const Room* Best = nullptr;
	for (const Room& R : Rooms)
	{
		const bool bKind = R.PoolKey.empty() || (W.bMixed ? R.PoolKey == "any" : R.PoolKey == HandKey(W.Kind));
		if (R.Lock.empty() && R.Version == W.Version && R.Mode == W.Mode && (W.City == "any" || W.City == R.City) && bKind && R.Size - R.Players >= W.Seats &&
			(!Best || R.Players > Best->Players))
		{
			Best = &R;
		}
	}
	return Best;
}

// ---- Friends on the same network ----------------------------------------------------------

std::string NearWord(const Friend& F)
{
	return Word("near") + Member("i", F.Id) + Member("n", F.Name) + Member("h", HandKey(F.Kind)) + Member("b", F.bBusy ? 1 : 0) + "}";
}

bool ReadNear(const std::string& Text, Friend& Out)
{
	Json::Value V;
	int Busy = 0;
	Mate M;
	if (!ReadWord(Text, V) || V["k"].Str() != "near" || !ReadMate(V, M) || !ReadInt(V["b"], 0, 1, Busy))
	{
		return false;
	}
	Out = Friend();
	Out.Id = M.Id;
	Out.Name = M.Name;
	Out.Kind = M.Kind;
	Out.bBusy = Busy == 1;
	return true;
}

std::string CallWord(const Call& C)
{
	return Word("call") + Member("t", C.To) + Member("c", C.Code) + Member("i", C.Id) + Member("n", C.Name) + "}";
}

bool ReadCall(const std::string& Text, Call& Out)
{
	Json::Value V;
	if (!ReadWord(Text, V) || V["k"].Str() != "call")
	{
		return false;
	}
	Out.To = V["t"].Str();
	Out.Code = CleanCode(V["c"].Str());
	Out.Id = V["i"].Str();
	Out.Name = CleanName(V["n"].Str());
	return IsWord(Out.To, 40) && !Out.Code.empty() && IsWord(Out.Id, 40) && !Out.Name.empty();
}

bool FriendList::Hear(const Friend& F, double Now)
{
	for (Friend& K : Kept)
	{
		if (K.Id == F.Id)
		{
			K.Name = F.Name;  // (as they are called now)
		}
	}
	for (Friend& Have : Around)
	{
		if (Have.Id == F.Id)
		{
			const bool bChanged = Have.Name != F.Name || Have.Kind != F.Kind || Have.bBusy != F.bBusy;
			Have = F;
			Have.Seen = Now;
			return bChanged;
		}
	}
	if (static_cast<int>(Around.size()) >= NearMost)
	{
		return false;
	}
	Around.push_back(F);
	Around.back().Seen = Now;
	return true;
}

bool FriendList::Forget(double Now)
{
	const std::size_t Before = Around.size();
	Around.erase(std::remove_if(Around.begin(), Around.end(), [Now](const Friend& F) { return Now - F.Seen > Away; }), Around.end());
	return Around.size() != Before;
}

void FriendList::Played(const std::string& Id, const std::string& Name)
{
	Drop(Id);
	Friend F;
	F.Id = Id;
	F.Name = Name;
	Kept.insert(Kept.begin(), F);
	if (static_cast<int>(Kept.size()) > KnownMost)
	{
		Kept.pop_back();
	}
}

void FriendList::Drop(const std::string& Id)
{
	Kept.erase(std::remove_if(Kept.begin(), Kept.end(), [&Id](const Friend& F) { return F.Id == Id; }), Kept.end());
}

bool FriendList::IsKnown(const std::string& Id) const
{
	return std::any_of(Kept.begin(), Kept.end(), [&Id](const Friend& F) { return F.Id == Id; });
}

// ---- Back to the match --------------------------------------------------------------------

void Comeback::Lost(double Now)
{
	if (Since < 0.0)
	{
		Since = Now;
		N = 0;
	}
	Next = N == 0 ? Now : Now + 3.0;
}

bool Comeback::Try(double Now)
{
	if (Since < 0.0 || Now < Next || Now - Since > Seats::KeepFor)
	{
		return false;
	}
	Next = Now + Seats::KeepFor;  // (not again before this try has failed: Lost)
	++N;
	return true;
}

double Comeback::Left(double Now) const
{
	return Since < 0.0 ? 0.0 : std::max(0.0, Seats::KeepFor - (Now - Since));
}

bool IsFinal(const std::string& Key)
{
	static const std::array<const char*, 6> Final{{"online.err_version", "online.err_room", "online.err_controls", "online.err_banned", "online.err_kicked", "online.host_left"}};
	return std::any_of(Final.begin(), Final.end(), [&Key](const char* K) { return Key == K; });
}

// ---- A squad on a local network -----------------------------------------------------------

void Party::Make(const std::string& Code, const Mate& Who, const std::string& Version, double Now)
{
	*this = Party();
	Mine = Who;
	Mine.Seen = Now;
	MyCode = Code;
	MyVersion = Version;
	List = {Mine};
	Where = State::In;
}

void Party::Join(const std::string& Code, const Mate& Who, const std::string& Version, double Now)
{
	*this = Party();
	Mine = Who;
	MyCode = Code;
	MyVersion = Version;
	Where = State::Asking;
	Asked = Now;
}

std::string Party::Leave()
{
	const std::string Bye = Where == State::None ? std::string() : Word("bye") + Member("c", MyCode) + Member("i", Mine.Id) + "}";
	*this = Party();
	return Bye;
}

void Party::Me(const std::string& Name, Hand Kind)
{
	Mine.Name = Name;
	Mine.Kind = Kind;
	for (Mate& M : List)
	{
		if (M.Id == Mine.Id)
		{
			M.Name = Name;
			M.Kind = Kind;
		}
	}
}

void Party::Go(const std::string& To)
{
	if (IsLeader())
	{
		Dest = To;
		Taken = ++Trip;
		Said = -1.0;  // (told at once)
	}
}

void Party::Kick(const std::string& Id)
{
	if (!IsLeader() || Id == Mine.Id)
	{
		return;
	}
	const std::size_t Before = List.size();
	List.erase(std::remove_if(List.begin(), List.end(), [&Id](const Mate& M) { return M.Id == Id; }), List.end());
	if (List.size() != Before)
	{
		Kicked.push_back(Id);
		if (static_cast<int>(Kicked.size()) > SquadMost)
		{
			Kicked.erase(Kicked.begin());
		}
		Said = -1.0;
	}
}

bool Party::Step(double Now)
{
	if (Where == State::Asking && Now - Asked > GiveUp)
	{
		Where = State::None;
		Wrong = Trouble::NotFound;
		return true;
	}
	if (Where != State::In)
	{
		return false;
	}
	bool bChanged = false;
	if (IsLeader())
	{
		const std::size_t Before = List.size();
		List.erase(std::remove_if(List.begin() + 1, List.end(), [Now](const Mate& M) { return Now - M.Seen > Silent; }), List.end());
		bChanged = List.size() != Before;
	}
	else if (Now - LeaderSeen > Silent)
	{
		// The leader is silent: the next leads. (Each device drops the same one, so the same next.)
		List.erase(List.begin());
		LeaderSeen = Now;
		for (Mate& M : List)
		{
			M.Seen = Now;
		}
		if (IsLeader())
		{
			// Where the squad was going was the old leader's word: a place on its own device is gone.
			Dest = !Dest.empty() && Dest[0] == ':' ? std::string() : Dest;
			Said = -1.0;
		}
		bChanged = true;
	}
	return bChanged;
}

std::string Party::LeaderWord() const
{
	std::string W = Word("squad") + Member("c", MyCode) + Member("v", MyVersion) + Member("t", Trip) + Member("g", Dest) + ",\"m\":[";
	for (std::size_t I = 0; I < List.size(); ++I)
	{
		W += (I ? "," : "") + MateText(List[I]);
	}
	W += "],\"x\":[";
	for (std::size_t I = 0; I < Kicked.size(); ++I)
	{
		W += (I ? "," : "") + Quoted(Kicked[I]);
	}
	return W + "]}";
}

std::vector<std::string> Party::Say(double Now)
{
	if (Where == State::None || (Said >= 0.0 && Now - Said < WordEvery))
	{
		return {};
	}
	Said = Now;
	if (IsLeader())
	{
		return {LeaderWord()};
	}
	return {Word("here") + Member("c", MyCode) + Member("v", MyVersion) + ",\"m\":" + MateText(Mine) + "}"};
}

bool Party::Hear(const std::string& Text, const std::string& From, double Now)
{
	Json::Value V;
	if (Where == State::None || !ReadWord(Text, V) || V["c"].Str() != MyCode)
	{
		return false;
	}
	const std::string& Kind = V["k"].Str();
	if (Kind == "bye")
	{
		const std::string& Id = V["i"].Str();
		if (Where != State::In || Id == Mine.Id)
		{
			return false;
		}
		const bool bLed = !List.empty() && List.front().Id == Id;
		const std::size_t Before = List.size();
		List.erase(std::remove_if(List.begin(), List.end(), [&Id](const Mate& M) { return M.Id == Id; }), List.end());
		if (bLed)
		{
			LeaderSeen = Now;
			for (Mate& M : List)
			{
				M.Seen = Now;
			}
			if (IsLeader())
			{
				Dest = !Dest.empty() && Dest[0] == ':' ? std::string() : Dest;
				Said = -1.0;
			}
		}
		return List.size() != Before;
	}
	if (Kind == "here")
	{
		Mate M;
		if (!IsLeader() || !ReadMate(V["m"], M) || M.Id == Mine.Id)
		{
			return false;
		}
		if (std::find(Kicked.begin(), Kicked.end(), M.Id) != Kicked.end())
		{
			return false;
		}
		for (Mate& Have : List)
		{
			if (Have.Id == M.Id)
			{
				const bool bChanged = Have.Name != M.Name || Have.Kind != M.Kind;
				M.Seen = Now;
				Have = M;
				return bChanged;
			}
		}
		if (V["v"].Str() != MyVersion || static_cast<int>(List.size()) >= SquadMost)
		{
			return false;  // (the leader's word says who is in and with what version: the asker sees why)
		}
		M.Seen = Now;
		List.push_back(M);
		Said = -1.0;
		return true;
	}
	if (Kind != "squad")
	{
		return false;
	}
	std::vector<Mate> Told;
	const Json::Value& Ms = V["m"];
	for (std::size_t I = 0; I < Ms.Size() && I < static_cast<std::size_t>(SquadMost); ++I)
	{
		Mate M;
		if (!ReadMate(Ms.At(I), M))
		{
			return false;
		}
		M.Seen = Now;
		Told.push_back(M);
	}
	int T = 0;
	const std::string& G = V["g"].Str();
	std::string Host;
	int Port = 0;
	const bool bPlace = G.empty() || (G[0] == ':' ? ReadAddress("0.0.0.0" + G, Host, Port) : ReadAddress(G, Host, Port));
	if (Told.empty() || !ReadInt(V["t"], 0, 1 << 30, T) || !bPlace)
	{
		return false;
	}
	const bool bInIt = std::any_of(Told.begin(), Told.end(), [this](const Mate& M) { return M.Id == Mine.Id; });
	if (IsLeader())
	{
		// Two leaders of one squad (the network was cut in two, or the old one is back): the one with
		// the longer list, then the lower id, stays.
		const std::string& Other = Told.front().Id;
		if (Other == Mine.Id || Told.size() < List.size() || (Told.size() == List.size() && Mine.Id < Other))
		{
			return false;
		}
		Where = State::Asking;
		Asked = Now;
		List.clear();
		return true;
	}
	if (Where == State::In && !List.empty() && Told.front().Id != List.front().Id && Now - LeaderSeen < Silent * 0.5)
	{
		return false;  // (a stranger's word with this code while our leader is still there)
	}
	if (!bInIt)
	{
		const Json::Value& X = V["x"];
		for (std::size_t I = 0; I < X.Size(); ++I)
		{
			if (X.At(I).Str() == Mine.Id)
			{
				*this = Party();
				Wrong = Trouble::Kicked;
				return true;
			}
		}
		if (Where == State::In)
		{
			// Unheard for a while (this device slept, its line was away), so left out: ask again.
			Where = State::Asking;
			Asked = Now;
			List.clear();
			return true;
		}
		if (V["v"].Str() != MyVersion || static_cast<int>(Told.size()) >= SquadMost)
		{
			Wrong = V["v"].Str() != MyVersion ? Trouble::Version : Trouble::Full;
			Where = State::None;
			return true;
		}
		return false;  // not let in yet
	}
	const bool bFirst = Where == State::Asking;
	bool bChanged = bFirst || Told.size() != List.size() || T != Trip;
	for (std::size_t I = 0; !bChanged && I < Told.size(); ++I)
	{
		bChanged = Told[I].Id != List[I].Id || Told[I].Name != List[I].Name || Told[I].Kind != List[I].Kind;
	}
	Where = State::In;
	Wrong = Trouble::None;
	List = Told;
	LeaderSeen = Now;
	LeaderFrom = From;
	Dest = G;
	Trip = T;
	if (bFirst)
	{
		// Joined while they play: go to them; joined in the menu: nowhere to go.
		Taken = Dest.empty() ? Trip : Trip - 1;
	}
	return bChanged;
}

bool Party::TakeGo(std::string& Address)
{
	if (Where != State::In || Taken == Trip)
	{
		return false;
	}
	Taken = Trip;
	Address = !Dest.empty() && Dest[0] == ':' ? LeaderFrom + Dest : Dest;
	return true;
}

} // namespace Wow::Online
