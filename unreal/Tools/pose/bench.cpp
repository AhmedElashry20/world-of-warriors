// The soldier's poses on the bench: draws him without the engine, in a second (Tools/pose/bench.sh).
#include "draw.h"

#include "Rules/WowBody.h"

using namespace Bench;

namespace
{
	// The clips Tools/import_epic.py dumped, turned to face as he does (they look the other way).
	class Shelf : public Wow::Body::IClips
	{
	public:
		Shelf(const std::string& Folder, const Model& Of) : Body(Of)
		{
			Wow::Json::Value J;
			Wow::Json::ParseFile(Folder + "/facts.json", J);
			for (const auto& K : J.O)
			{
				Clip C = LoadClip(Folder + "/" + K.first + ".clip", Body.Bones, Body.Rest);
				for (std::vector<Place>& F : C.Frames)
				{
					F[0] = {Quat{0.0, 1.0, 0.0, 0.0} * F[0].Q, {}};
				}
				All[K.first] = {std::move(C), {K.second["seconds"].N, K.second["pace"].N, K.second["cycles"].N, K.second["at"].N}};
			}
		}
		bool Find(const std::string& Name, Wow::Body::ClipFacts& Out) const override
		{
			const auto It = All.find(Name);
			if (It == All.end()) return false;
			Out = It->second.second;
			return true;
		}
		std::vector<Place> At(const std::string& Name, double Time) const { return Bench::At(All.at(Name).first, Time); }
		// Laid over each other by weight, as the engine does.
		std::vector<Place> Mixed(const std::vector<Wow::Body::Played>& Mix) const
		{
			std::vector<Place> Out;
			double Sum = 0.0;
			for (const auto& P : Mix)
			{
				const std::vector<Place> A = At(P.Name, P.Time);
				Sum += P.Weight;
				if (Out.empty()) { Out = A; continue; }
				for (size_t I = 0; I < Out.size(); ++I) Out[I] = Out[I].Toward(A[I], P.Weight / Sum);
			}
			return Out.empty() ? Body.Rest : Out;
		}

	private:
		const Model& Body;
		std::map<std::string, std::pair<Clip, Wow::Body::ClipFacts>> All;
	};

	// The look set's four weapons are named by how they are held, the others (Tools/export_weapons.sh) by their keys.
	std::string GunFile(const std::string& Import, const std::string& Name)
	{
		const bool bHold = Name == "rifle" || Name == "marksman" || Name == "pistol" || Name == "shotgun";
		return Import + (bHold ? "/gun_" : "/../Weapons/gun_") + Name + ".glb";
	}
	bool Small(const std::string& Name) { return Name == "pistol" || Name == "mac10" || Name == "tec9" || Name == "m1911"; }
	const std::map<std::string, int> Others = {{"ak47", 0}, {"m14", 1}, {"m14_scope", 1}, {"m700_scope", 1}, {"mp5", 0}, {"mac10", 0}, {"tec9", 0}, {"lmg", 0}};

	double Word(const std::string& Text, const std::string& Key, double Else, double* Second = nullptr)
	{
		const size_t P = (" " + Text).find(" " + Key + "=");
		if (P == std::string::npos) return Else;
		const std::string V = Text.substr(P + Key.size() + 1);
		const double A = std::strtod(V.c_str(), nullptr);
		const size_t C = V.find_first_of(", ");
		if (Second && C != std::string::npos && V[C] == ',') *Second = std::strtod(V.c_str() + C + 1, nullptr);
		return A;
	}

	std::vector<Place> InBody(const Model& M, const std::vector<Place>& Local)
	{
		std::vector<Place> Out(Local.size());
		for (size_t I = 0; I < Local.size(); ++I)
		{
			Out[I] = M.Parent[I] < 0 ? Local[I] : Out[static_cast<size_t>(M.Parent[I])] * Local[I];
		}
		return Out;
	}
}

int main(int N, char** A)
{
	const std::string Import = A[1], Clips = A[2], Out = A[3], What = A[4];
	const Model Body = Load(Import + "/body.glb");
	Sheet S{360, 420, 6, {}};
	if (What == "raw")
	{
		// Clips as they are: name[@time] ...
		for (int K = 5; K < N; ++K)
		{
			std::string Name = A[K];
			double T = 0.0;
			if (const size_t P = Name.find('@'); P != std::string::npos)
			{
				T = std::stod(Name.substr(P + 1));
				Name = Name.substr(0, P);
			}
			Clip C;
			if (Name == "rest") C.Frames = {Body.Rest};
			else if (Name.rfind("old_", 0) == 0)
			{
				const auto It = Body.Clips.find(Name.substr(4));
				if (It == Body.Clips.end()) { std::fprintf(stderr, "none: %s\n", Name.c_str()); continue; }
				C.Frames = It->second;
				C.Seconds = Body.Seconds.at(Name.substr(4));
			}
			else C = LoadClip(Clips + "/" + Name + ".clip", Body.Bones, Body.Rest);
			std::printf("%s: %.2f s, %zu frames\n", Name.c_str(), C.Seconds, C.Frames.size());
			std::vector<Tri> T3;
			Skin(Body, InBody(Body, At(C, T)), T3);
			for (const double Yaw : {0.0, 90.0, 180.0})
			{
				View V;
				V.Yaw = Yaw;
				S.Add(T3, V);
			}
		}
	}
	if (What == "strip")
	{
		// name yaw count: moments of a clip, the root held still and turned to look ahead.
		S = {240, 330, std::stoi(A[7]), {}};
		for (int K = 5; K + 2 < N; K += 3)
		{
			const Clip C = LoadClip(Clips + "/" + A[K] + ".clip", Body.Bones, Body.Rest);
			for (int I = 0; I < std::stoi(A[K + 2]); ++I)
			{
				std::vector<Place> P = At(C, C.Seconds * I / std::stoi(A[K + 2]));
				P[0].P = Quat{0, 1, 0, 0}.Turn(P[0].P);
				P[0].Q = Quat{0, 1, 0, 0} * P[0].Q;
				std::vector<Tri> T3;
				Skin(Body, InBody(Body, P), T3);
				View V;
				V.Yaw = std::stod(A[K + 1]);
				V.Wide = 2.0;
				S.Add(T3, V);
			}
		}
	}
	if (What == "guns")
	{
		// Each weapon from its right side (muzzle to the right) and from above, 0.05 m squares: to read its grips off.
		S = {900, 420, 2, {}};
		std::vector<std::string> Names(A + 5, A + N);
		if (Names.empty()) Names = {"rifle", "marksman", "shotgun", "pistol"};
		for (const std::string& G : Names)
		{
			const Model Gun = Load(GunFile(Import, G));
			for (const double Pitch : {0.0, 89.9})
			{
				std::vector<Tri> T3;
				Stand(Gun, {{}, {}}, T3);
				for (int I = -14; I <= 10; ++I)
				{
					for (int J = -4; J <= 4; ++J)
					{
						const Vec3 At = Pitch < 1.0 ? Vec3{0.06, J * 0.05, I * 0.05} : Vec3{J * 0.05, 0.2, I * 0.05};
						Dot(At, I == 0 || J == 0 ? 0.0035 : 0.002, I % 2 == 0 && J % 2 == 0 ? Vec3{1.0, 0.1, 0.1} : Vec3{1.0, 0.8, 0.1}, T3);
					}
				}
				View V;
				V.Yaw = 90.0;
				V.Pitch = Pitch;
				V.Wide = Small(G) ? 0.45 : 1.05;
				V.Ground = -0.6;
				V.Middle = {0.0, 0.0, Small(G) ? -0.05 : -0.08};
				S.Add(T3, V);
			}
		}
	}
	if (What == "act")
	{
		// What he is told to do, and pictures of it: "stance=1 v=0,1.6 ads=1 ... t=1.5 n=6 every=0.1 yaw=90,45".
		// Several parts are parted by ';': the pictures are of the last. First word: the size "240x330x8" (columns).
		std::sscanf(A[5], "%dx%dx%d", &S.W, &S.H, &S.Cols);
		const Shelf Clips_(Clips, Body);
		Wow::Body::Rig Rig;
		if (!Rig.Learn(Body.Bones, Body.Parent, Body.Rest)) { std::fprintf(stderr, "not his skeleton\n"); return 1; }
		static const char* const Kinds[] = {"rifle", "marksman", "shotgun", "pistol"};
		std::map<int, Model> Guns;
		for (int K = 0; K < 4; ++K) Guns[K] = Load(Import + "/gun_" + Kinds[K] + ".glb");
		const Model Magazine = Load(Import + "/mag_rifle.glb");
		for (int K = 6; K < N; ++K)
		{
			Wow::Body::Mover M;
			Wow::Body::Order O;
			O.bGone = true;
			std::stringstream Parts(A[K]);
			std::string Part;
			std::vector<std::string> All;
			while (std::getline(Parts, Part, ';')) All.push_back(Part);
			const double Dt = 1.0 / 60.0;
			double Spin = 0.0;
			for (size_t Pt = 0; Pt < All.size(); ++Pt)
			{
				const std::string& T = All[Pt];
				double Ahead = 0.0, View2 = 1e9, FloorR = 0.0;
				const double Across = Word(T, "v", 0.0, &Ahead);
				const Vec3 V{Across, Word(T, "rise", 0.0), -Ahead};
				O.Stance = static_cast<int>(Word(T, "stance", 0.0));
				O.bSprinting = Word(T, "sprint", 0.0) > 0.0;
				O.bGrounded = Word(T, "air", 0.0) <= 0.0;
				O.bThreat = Word(T, "threat", 1.0) > 0.0;
				O.Ads = Word(T, "ads", 0.0);
				O.Pitch = Word(T, "pitch", 0.0) * Wow::Math::Pi / 180.0;
				O.Lean = Word(T, "lean", 0.0);
				O.Kind = static_cast<Wow::Body::Hold>(static_cast<int>(Word(T, "gun", 0.0)));
				O.bHandsFree = Word(T, "bare", 0.0) > 0.0;
				// "key=ak47": a weapon of its own model.
				O.Key.clear();
				if (const size_t At = (" " + T).find(" key="); At != std::string::npos)
				{
					O.Key = T.substr(At + 4, T.find(' ', At + 4) - At - 4);
					O.Kind = static_cast<Wow::Body::Hold>(Others.at(O.Key));
				}
				O.Floor[0] = Word(T, "floor", 0.0, &FloorR);
				O.Floor[1] = FloorR;
				O.Over = static_cast<int>(Word(T, "over", 0.0));
				O.bSwims = Word(T, "swim", 0.0) > 0.0;
				O.Does = static_cast<int>(Word(T, "does", 0.0));
				O.Throws += Word(T, "throw", 0.0) > 0.0 ? 1 : 0;
				O.Strikes += Word(T, "strike", 0.0) > 0.0 ? 1 : 0;
				const double OverFor = Word(T, "overfor", 0.8);
				Spin = Word(T, "spin", 0.0) * Wow::Math::Pi / 180.0;
				const double Long = Word(T, "t", 1.5), Every = Word(T, "every", 0.1), Reload = Word(T, "reload", 0.0), Hit = Word(T, "hit", 0.0), Fire = Word(T, "fire", 0.0);
				const int Shots = static_cast<int>(Word(T, "n", 1.0));
				const double Yaw = Word(T, "yaw", 30.0, &View2);
				if (Hit > 0.0) M.Hit({{Word(T, "hx", 0.1), Word(T, "hy", 1.3), -0.1}, {Word(T, "px", 0.0), 0.0, Word(T, "pz", 1.0)}, Hit});
				const bool bLast = Pt + 1 == All.size();
				int Taken = 0;
				for (double At = 0.0; At < (bLast ? Long + Every * (Shots - 1) + Dt : Long); At += Dt)
				{
					O.Yaw += Spin * Dt;
					O.Velocity = Wow::Math::RotateYaw(V, O.Yaw);
					O.Feet += O.Velocity * Dt;
					O.Feet.Y = 0.0;
					O.Reload = Reload > 0.0 && At < Reload ? At / Reload : -1.0;
					O.OverShare = std::min(1.0, At / OverFor);
					O.Shots = Fire > 0.0 ? static_cast<uint32_t>(At * Fire) : 0;
					M.Step(O, Dt, Clips_);
					O.bGone = false;
					std::vector<Place> P = Clips_.Mixed(M.Clips());
					M.Solve(Rig, P);
					if (bLast && Taken < Shots && At + 1e-9 >= Long + Every * Taken)
					{
						++Taken;
						std::vector<Tri> T3;
						Skin(Body, InBody(Body, P), T3);
						const int G = static_cast<int>(O.Kind);
						if (!O.bHandsFree && G < 4)
						{
							Model Gun = O.Key.empty() ? Guns.at(G) : Load(GunFile(Import, O.Key));
							for (Bench::Part& Q : Gun.Parts) for (Vertex& X : Q.V) X.P = X.P * M.WeaponSize;
							Stand(Gun, M.WeaponAt, T3);
							if (G == 0 && O.Key.empty() && M.bMagazineShown) Stand(Magazine, M.MagazineAt, T3);
						}
						if (Word(T, "shape", 0.0) > 0.0)
						{
							// What the server hits: the head's ball and the body's ends.
							const bool bLow = O.Stance == 1;
							const Vec3 Head = O.Stance == 2 ? Vec3{0.0, 0.24, -0.6} : O.Stance == 3 ? Vec3{0.0, 0.68, 0.3} : Vec3{0.35 * O.Lean, (bLow ? 1.0 : 1.66) - 0.08 * std::fabs(O.Lean), bLow ? -0.25 : 0.0};
							Dot(Head, 0.13, {0.9, 0.1, 0.1}, T3);
						}
						for (const double Y : {Yaw, View2})
						{
							if (Y > 1e8) continue;
							View Vw;
							Vw.Yaw = Y;
							Vw.Pitch = Word(T, "tip", 6.0);
							Vw.Wide = Word(T, "wide", 1.7);
							Vw.Middle = {Word(T, "x", 0.0), Word(T, "y", 0.95), Word(T, "z", 0.0)};
							S.Add(T3, Vw);
						}
					}
				}
			}
		}
	}
	if (What == "facts")
	{
		// What each clip does: its length, how far the root goes, where the left foot is on the ground.
		const auto Of = [&Body](const char* Name) { return static_cast<size_t>(std::find(Body.Bones.begin(), Body.Bones.end(), Name) - Body.Bones.begin()); };
		const size_t L = Of("CC_Base_L_Foot"), R = Of("CC_Base_R_Foot"), Hip = Of("CC_Base_Hip"), Head = Of("CC_Base_Head");
		for (int K = 5; K < N; ++K)
		{
			const Clip C = LoadClip(Clips + "/" + A[K] + ".clip", Body.Bones, Body.Rest);
			if (C.Frames.empty()) continue;
			const std::vector<Place> F0 = InBody(Body, C.Frames.front()), F1 = InBody(Body, C.Frames.back());
			const Vec3 Went = C.Frames.back()[0].P - C.Frames.front()[0].P;
			const Quat Q = C.Frames.front()[0].Q, Q1 = C.Frames.back()[0].Q;
			std::printf("%-14s %.3f s %3zu frames, root goes (%.3f %.3f %.3f) = %.2f m/s, root turn (%.2f %.2f %.2f %.2f)->(%.2f %.2f %.2f %.2f) hip y %.3f..%.3f head %.3f feet L(%.2f %.3f %.2f) R(%.2f %.3f %.2f)\n", A[K], C.Seconds, C.Frames.size(), Went.X, Went.Y, Went.Z,
				Went.Length() / std::max(C.Seconds, 0.01), Q.X, Q.Y, Q.Z, Q.W, Q1.X, Q1.Y, Q1.Z, Q1.W, F0[Hip].P.Y, F1[Hip].P.Y, F0[Head].P.Y, F0[L].P.X, F0[L].P.Y, F0[L].P.Z, F0[R].P.X, F0[R].P.Y, F0[R].P.Z);
		}
		return 0;
	}
	S.Write(Out);
	return 0;
}
