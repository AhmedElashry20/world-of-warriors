// The city listened to, in the game itself: at a list of places and hours of a map, which sounds play and how
// loud, that the living fall silent at a shot and come back, how shots sound from each kind of place, and a
// whole fight. What goes to the loudspeakers is written down as wav files (Saved/Listen), silently and without
// drawing; Tools/listen.py measures and pictures them. Tools/listen.sh runs it:
//   -WowStops="name,kind of place,hour,wind,rain,dust;..."   where to listen (default: Stops() below; the kinds
//                                                             are those of Content/Data/Ambience/<Level>.json;
//                                                             "car": beside a parked one, which is blown up and burns)
//   -WowListen=30                                             seconds at each

#include "Misc/AutomationTest.h"

#if WITH_DEV_AUTOMATION_TESTS

#include "Audio/WowAmbienceSubsystem.h"
#include "Audio/WowSoundSubsystem.h"
#include "AudioMixerBlueprintLibrary.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Core/WowConvert.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameState.h"
#include "GameFramework/PlayerController.h"
#include "HAL/FileManager.h"
#include "Kismet/GameplayStatics.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"
#include "Player/WowCharacter.h"
#include "Rules/WowCombat.h"
#include "World/WowStreetHarm.h"

namespace
{
	constexpr double SettleFor = 4.0;      // seconds: the streets' voices find their places
	constexpr double WriteFor = 3.0;       // ... a recording is put away

	struct FStop
	{
		FString Name;
		FString Kind;
		Wow::Ambience::Air Air;
	};

	const TCHAR* Stops()
	{
		return TEXT("market,market,17.5,4,0,0;cafe,cafe,21,3,0,0;smith,smith,11,3,0,0;quay,quay,17,6,0,0;road,road,8,3,0,0;yard,yard,17.8,3,0,0;")
			TEXT("dusk,palm,17.6,3,0,0;gale,palm,15,12,0,0.3;rain,awning,16,6,1,0;dead,lane,3.5,2,0,0;well,well,10,3,0,0");
	}

	bool Lives(const Wow::Ambience::Sound& S)
	{
		using Wow::Ambience::Nature;
		return S.Of == Nature::People || S.Of == Nature::Bird || S.Of == Nature::Beast;
	}
}

class FWowListenCommand : public IAutomationLatentCommand
{
public:
	explicit FWowListenCommand(FAutomationTestBase* InTest) : Test(InTest)
	{
		FString Line;
		if (!FParse::Value(FCommandLine::Get(), TEXT("WowStops="), Line, false) || !Line.Contains(TEXT(",")))
		{
			Line = Stops();
		}
		TArray<FString> Each;
		Line.TrimQuotes().ParseIntoArray(Each, TEXT(";"));
		for (const FString& One : Each)
		{
			TArray<FString> P;
			One.ParseIntoArray(P, TEXT(","));
			if (P.Num() != 6)
			{
				Test->AddError(FString::Printf(TEXT("Not a stop: %s"), *One));
				continue;
			}
			FStop S;
			S.Name = P[0];
			S.Kind = P[1];
			S.Air.Hour = FCString::Atod(*P[2]);
			S.Air.Wind = FCString::Atod(*P[3]);
			S.Air.Rain = FCString::Atod(*P[4]);
			S.Air.Dust = FCString::Atod(*P[5]);
			List.Add(S);
		}
		FParse::Value(FCommandLine::Get(), TEXT("WowListen="), For);
	}

	virtual bool Update() override
	{
		UWorld* World = nullptr;
		for (const FWorldContext& Context : GEngine->GetWorldContexts())
		{
			World = Context.WorldType == EWorldType::Game ? Context.World() : World;
		}
		APlayerController* PC = World ? World->GetFirstPlayerController() : nullptr;
		if (!PC || !World->GetGameState<AWowGameState>())
		{
			return false;
		}
		City = World->GetSubsystem<UWowAmbienceSubsystem>();
		Sounds = World->GetSubsystem<UWowSoundSubsystem>();
		Me = PC->GetPawn<AWowCharacter>();
		if (!City || !Sounds || !City->IsLoaded())
		{
			Test->AddError(TEXT("This map has no life to listen to"));
			return true;
		}
		// Nobody else about: their fight would silence the street.
		for (TActorIterator<AWowCharacter> It(World); It; ++It)
		{
			if (*It != Me)
			{
				It->Destroy();
			}
		}
		if (!Ear.IsValid())
		{
			Ear = World->SpawnActor<ACameraActor>();
			Ear->GetCameraComponent()->bConstrainAspectRatio = false;
			Folder = FPaths::ConvertRelativePathToFull(FPaths::ProjectSavedDir() / TEXT("Listen"));
			IFileManager::Get().MakeDirectory(*Folder, true);
			Level = FPaths::GetBaseFilename(World->GetOutermost()->GetName());
			// As fast as the machine can, in even steps: what is written is as long as what was played.
			FApp::SetUseFixedTimeStep(true);
			FApp::SetFixedDeltaTime(1.0 / 30.0);
			Begin(World);
		}
		if (PC->GetViewTarget() != Ear.Get())
		{
			PC->SetViewTarget(Ear.Get());
		}
		const double T = World->GetTimeSeconds() - Since;
		switch (Part)
		{
		case EPart::Stop: return DuringStop(World, T);
		case EPart::Hush: return DuringHush(World, T);
		case EPart::Shots: return DuringShots(World, T);
		case EPart::Fight: return DuringFight(World, T);
		default: return Close(World, T);
		}
	}

private:
	enum class EPart : uint8 { Stop, Hush, Shots, Fight, Close };

	void Begin(const UWorld* World)
	{
		Since = World->GetTimeSeconds();
		bRecording = false;
		Heard.Reset();
		Counted.Reset();
		Most = MostPlaying = 0;
		Done = 0;
	}

	// The next stop's ear: beside its first place that has room to stand by it. False: this city has none.
	bool Stand(UWorld* World, const FString& Kind)
	{
		if (Kind == TEXT("car"))
		{
			UWowStreetHarm* Streets = World->GetSubsystem<UWowStreetHarm>();
			FVector Car;
			if (!Streets || !Me.IsValid() || !Streets->NearestCar(Me->GetActorLocation(), Car))
			{
				return false;
			}
			const Wow::Vec3 At = WowConvert::ToRules(Car);
			for (int32 I = 0; I < 12; ++I)
			{
				const double Turn = 2.0 * PI * I / 12;
				if (StandAt(World, {At.X + FMath::Cos(Turn) * 7.0, 0.0, At.Z + FMath::Sin(Turn) * 7.0}, Car))
				{
					Streets->Blasted(Car, nullptr);
					return true;
				}
			}
			return false;
		}
		for (const Wow::Ambience::Place& P : City->Life().PlacesOf(TCHAR_TO_UTF8(*Kind)))
		{
			for (int32 I = 0; I < 12; ++I)
			{
				const double Turn = 2.0 * PI * I / 12;
				const double Out = I % 2 ? 4.5 : 2.5;
				const Wow::Vec3 By{P.At.X + FMath::Cos(Turn) * Out, 0.0, P.At.Z + FMath::Sin(Turn) * Out};
				if (StandAt(World, By, WowConvert::ToUnreal(P.At)))
				{
					return true;
				}
			}
		}
		return false;
	}

	bool StandAt(UWorld* World, const Wow::Vec3& By, const FVector& Facing)
	{
		// The ground from above: on a roof is not in the street.
		const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
		const FVector High = WowConvert::ToUnreal({By.X, 40.0, By.Z});
		FHitResult Down;
		if (!World->LineTraceSingleByObjectType(Down, High, High - FVector(0.0, 0.0, 6000.0), Statics) || FMath::Abs(Down.Location.Z) > 250.0)
		{
			return false;
		}
		const FVector Head = Down.Location + FVector(0.0, 0.0, 170.0);
		Ear->SetActorLocationAndRotation(Head, (FVector(Facing.X, Facing.Y, Head.Z) - Head).Rotation());
		return true;
	}

	void Record(UWorld* World)
	{
		bRecording = true;
		RecordFrom = FPlatformTime::Seconds();
		UAudioMixerBlueprintLibrary::StartRecordingOutput(World, static_cast<float>(For) + 40.f);
	}
	void PutAway(UWorld* World, const FString& Name)
	{
		bRecording = false;
		UAudioMixerBlueprintLibrary::StopRecordingOutputToAnyPath(World, EAudioRecordingExportType::WavFile, Level + TEXT("_") + Name, Folder);
	}

	void Listen()
	{
		const Wow::Ambience::Scene& Life = City->Life();
		for (const Wow::Ambience::Voice& V : Life.Voices())
		{
			const Wow::Ambience::Sound& S = Life.Sounds()[static_cast<std::size_t>(V.Sound)];
			TPair<int32, double>& H = Heard.FindOrAdd(UTF8_TO_TCHAR(S.Id.c_str()), TPair<int32, double>(0, -99.0));
			bool bKnown = false;
			Counted.Add(V.Id, &bKnown);
			H.Key += bKnown ? 0 : 1;
			H.Value = FMath::Max(H.Value, V.Db + S.Loud);
		}
		Most = FMath::Max(Most, static_cast<int32>(Life.Voices().size()));
		MostPlaying = FMath::Max(MostPlaying, City->Voices());
	}

	// The living near the ear that sound now.
	int32 Living() const
	{
		int32 N = 0;
		const Wow::Ambience::Scene& Life = City->Life();
		for (const Wow::Ambience::Voice& V : Life.Voices())
		{
			N += Lives(Life.Sounds()[static_cast<std::size_t>(V.Sound)]) && V.Distance < Wow::Ambience::HushWithin * 0.6 ? 1 : 0;
		}
		return N;
	}

	Wow::Vec3 Here() const { return WowConvert::ToRules(Ear->GetActorLocation()); }

	void Shoot(const TCHAR* Kind, bool bOwn, const FVector& From, const FVector& To, bool bCan = false)
	{
		Wow::WeaponData Gun = Wow::WeaponData::Rifle();
		Gun.Id = TCHAR_TO_UTF8(Kind);
		Gun.Sound = Gun.Id;
		Gun.Pellets = 1;
		Sounds->Volley(bOwn ? Me.Get() : nullptr, From, {To}, Gun, bCan);
	}

	// `Metres` off, round by `Turn` (radians) from where the ear looks; `bClear`: in sight of it, as near to that
	// side as the houses leave it (else where a shot of theirs has to go round them).
	FVector Off(double Metres, double Turn, bool bClear = false) const
	{
		const FVector Eye = Ear->GetActorLocation();
		const FCollisionObjectQueryParams Statics(FCollisionObjectQueryParams::AllStaticObjects);
		for (int32 I = 0; bClear && I < 72; ++I)
		{
			const FVector To = Off(Metres, Turn + FMath::DegreesToRadians((I % 2 ? 2.5 : -2.5) * I));
			FHitResult Hit;
			if (!Ear->GetWorld()->LineTraceSingleByObjectType(Hit, Eye, To, Statics))
			{
				return To;
			}
		}
		return Eye + Ear->GetActorRotation().Vector().RotateAngleAxis(FMath::RadiansToDegrees(Turn), FVector::UpVector) * Metres * 100.0;
	}

	// One whose bullet goes by the ear, a metre and a half beside it.
	void PassBy(double Metres)
	{
		const FVector From = Off(Metres, 0.25, true);
		const FVector Eye = Ear->GetActorLocation();
		const FVector Way = (Eye - From).GetSafeNormal();
		Shoot(TEXT("rifle"), false, From, Eye + Way * 3000.0 + FVector::CrossProduct(Way, FVector::UpVector) * 150.0 * (1.0 + 3000.0 / FMath::Max(1.0, FVector::Dist(From, Eye))));
	}

	bool DuringStop(UWorld* World, double T)
	{
		if (Index >= List.Num())
		{
			Next(World, EPart::Hush);
			return false;
		}
		const FStop& S = List[Index];
		if (Done == 0)
		{
			if (!Stand(World, S.Kind))
			{
				Test->AddInfo(FString::Printf(TEXT("LISTEN %s %s: no %s here"), *Level, *S.Name, *S.Kind));
				++Index;
				return false;
			}
			City->HoldAir(S.Air);
			Done = 1;
			return false;
		}
		if (T < SettleFor)
		{
			return false;
		}
		if (Done == 1)
		{
			if (!bRecording)
			{
				Record(World);
			}
			Listen();
			if (T < SettleFor + For)
			{
				return false;
			}
			// (The whole game without drawing, its sounds mixed in the same thread: no more than this is the mixing.)
			const double Took = (FPlatformTime::Seconds() - RecordFrom) / For * 100.0;
			PutAway(World, S.Name);
			Done = 2;
			const Wow::Vec3 At = Here();
			FString What;
			Heard.ValueSort([](const TPair<int32, double>& A, const TPair<int32, double>& B) { return A.Value > B.Value; });
			for (const TPair<FString, TPair<int32, double>>& H : Heard)
			{
				What += FString::Printf(TEXT(" %s x%d %.0f,"), *H.Key, H.Value.Key, H.Value.Value);
			}
			Test->AddInfo(FString::Printf(TEXT("LISTEN %s %s at (%.0f, %.0f) %.1fh wind %.0f rain %.1f, %s: %d voices at most, %d playing, %.0f %% of a core:%s"), *Level, *S.Name,
				At.X, At.Z, S.Air.Hour, S.Air.Wind, S.Air.Rain, UTF8_TO_TCHAR(Wow::Acoustics::PlaceName(Sounds->Place())), Most, MostPlaying, Took, *What));
			Test->TestTrue(FString::Printf(TEXT("%s: something is heard at the %s"), *Level, *S.Name), Heard.Num() >= 2);
			Test->TestTrue(FString::Printf(TEXT("%s: the %s keeps within its voices"), *Level, *S.Name), Most <= Wow::Ambience::MaxVoices);
			// (What sounds has a recording and a component: the rules' voices are really playing.)
			Test->TestTrue(FString::Printf(TEXT("%s: what the %s has is really playing (%d of %d)"), *Level, *S.Name, MostPlaying, Most), MostPlaying >= Most * 3 / 4);
			return false;
		}
		if (T > SettleFor + For + WriteFor)
		{
			++Index;
			Begin(World);
		}
		return false;
	}

	// One's own shot in the market at its busiest.
	bool DuringHush(UWorld* World, double T)
	{
		constexpr double ShotAt = 14.0;
		if (Done == 0)
		{
			FStop S;
			S.Air.Hour = 17.5;
			S.Air.Wind = 3.0;
			City->HoldAir(S.Air);
			if (!Me.IsValid() || (!Stand(World, TEXT("market")) && !Stand(World, TEXT("cafe"))))
			{
				Test->AddError(TEXT("No market to shoot in"));
				Next(World, EPart::Shots);
				return false;
			}
			Record(World);
			Before = After = Again = 0;
			Done = 1;
		}
		const double Past = T - ShotAt;
		if (Past < 0.0)
		{
			Before = FMath::Max(Before, Living());
			return false;
		}
		if (Done == 1)
		{
			Shoot(TEXT("rifle"), true, Off(0.8, 0.0), Off(120.0, 0.4));
			Done = 2;
			return false;
		}
		if (Past > 0.4 && Past < Wow::Ambience::HushSeconds - 0.5)
		{
			After = FMath::Max(After, Living());
		}
		else if (Past > Wow::Ambience::HushSeconds)
		{
			Again = FMath::Max(Again, Living());
		}
		if (Done == 2 && Past > Wow::Ambience::HushSeconds + Wow::Ambience::ReturnSeconds + 8.0)
		{
			PutAway(World, TEXT("hush"));
			Test->AddInfo(FString::Printf(TEXT("HUSH %s: %d living voices before a shot, %d after it, %d when they are back"), *Level, Before, After, Again));
			Test->TestTrue(Level + TEXT(": the market lives before the shot"), Before >= 2);
			Test->TestEqual(Level + TEXT(": everything living stops at it"), After, 0);
			Test->TestTrue(Level + TEXT(": and comes back"), Again >= 2);
			Done = 3;
			Written = T;
		}
		if (Done == 3 && T > Written + WriteFor)
		{
			Next(World, EPart::Shots);
		}
		return false;
	}

	// From each kind of place the city has: one's own, one 40 m off, one 150 m off, one passing the ear, one
	// with a can, a grenade 30 m off.
	bool DuringShots(UWorld* World, double T)
	{
		if (Spots.IsEmpty() && !bLooked)
		{
			bLooked = true;
			Trying = 0;
			for (const TCHAR* K : {TEXT("lane"), TEXT("street"), TEXT("square"), TEXT("road"), TEXT("market"), TEXT("wall"), TEXT("palm")})
			{
				const std::vector<Wow::Ambience::Place>& P = City->Life().PlacesOf(TCHAR_TO_UTF8(K));
				for (std::size_t I = 0; I < P.size() && I < 9; I += 2)
				{
					Tries.Add(P[I]);
				}
			}
		}
		// Stand at one after another until each kind of place has been found once (half a second each: the rays).
		if (Trying < Tries.Num() && Spots.Num() < Wow::Acoustics::PlaceKinds)
		{
			if (Done == 0)
			{
				const Wow::Ambience::Place& P = Tries[Trying];
				if (!StandAt(World, {P.At.X, 0.0, P.At.Z}, WowConvert::ToUnreal(P.At + Wow::Vec3{P.DirX * 9.0, 0.0, P.DirZ * 9.0})))
				{
					++Trying;
					return false;
				}
				Since = World->GetTimeSeconds();
				Done = 1;
				return false;
			}
			if (T > 0.6)
			{
				const Wow::Acoustics::Place P = Sounds->Place();
				if (!Spots.Contains(P))
				{
					Spots.Add(P, Ear->GetActorTransform());
				}
				++Trying;
				Done = 0;
			}
			return false;
		}
		if (Trying < 10000)
		{
			Trying = 10000;
			Spots.GetKeys(Left);
			Done = 0;
		}
		if (Left.IsEmpty())
		{
			Next(World, EPart::Fight);
			return false;
		}
		const FString Name = UTF8_TO_TCHAR(Wow::Acoustics::PlaceName(Left[0]));
		if (Done == 0)
		{
			Ear->SetActorTransform(Spots[Left[0]]);
			Since = World->GetTimeSeconds();
			Done = 1;
			return false;
		}
		const double At[] = {1.5, 4.5, 7.5, 10.5, 12.0, 14.5};
		if (Done == 1 && T > 1.0)
		{
			Record(World);
			Done = 2;
		}
		else if (Done >= 2 && Done < 8 && T > At[Done - 2])
		{
			switch (Done)
			{
			case 2: Shoot(TEXT("rifle"), true, Off(0.8, 0.0), Off(120.0, 0.0)); break;
			case 3: Shoot(TEXT("rifle"), false, Off(40.0, 0.9, true), Off(60.0, 2.4)); break;
			case 4: Shoot(TEXT("sniper"), false, Off(150.0, -0.9), Off(170.0, 2.2)); break;
			case 5: PassBy(60.0); break;
			case 6: Shoot(TEXT("rifle"), true, Off(0.8, 0.0), Off(120.0, 0.0), true); break;
			default: Sounds->Burst(Wow::Throwables::Frag, Off(30.0, 0.5, true)); break;
			}
			++Done;
		}
		else if (Done == 8 && T > 19.0)
		{
			PutAway(World, TEXT("shots_") + Name);
			const Wow::Vec3 P = Here();
			Test->AddInfo(FString::Printf(TEXT("SHOTS %s in the %s at (%.0f, %.0f)"), *Level, *Name, P.X, P.Z));
			Done = 9;
		}
		else if (Done == 9 && T > 19.0 + WriteFor)
		{
			Left.RemoveAt(0);
			Done = 0;
			if (Left.IsEmpty())
			{
				Next(World, EPart::Fight);
			}
		}
		return false;
	}

	// Everybody at once, in the market: one's own bursts, eight others from ten to two hundred metres, two grenades.
	bool DuringFight(UWorld* World, double T)
	{
		constexpr double Long = 12.0;
		if (Done == 0)
		{
			Stand(World, TEXT("market"));
			Record(World);
			Done = 1;
			Fired = Boomed = 0;
			return false;
		}
		if (Done == 1)
		{
			// (Ten rounds a second each, a second on and a half off, each in his own step.)
			for (; Fired < static_cast<int32>(T * 10.0) && T < Long; ++Fired)
			{
				const double When = Fired / 10.0;
				for (int32 Who = 0; Who < 9; ++Who)
				{
					if (FMath::Fmod(When + Who * 0.37, 1.5) > 1.0)
					{
						continue;
					}
					const double Far = Who == 0 ? 0.8 : 10.0 * FMath::Pow(20.0, (Who - 1) / 7.0);
					const TCHAR* Kind = Who % 3 == 0 ? TEXT("rifle") : (Who % 3 == 1 ? TEXT("smg") : TEXT("lmg"));
					Shoot(Kind, Who == 0, Off(Far, Who * 2.4), Off(Far * 1.4 + 20.0, Who * 2.4 + 3.0));
				}
			}
			if (Boomed < 2 && T > 5.0 + 3.0 * Boomed)
			{
				Sounds->Burst(Wow::Throwables::Frag, Off(Boomed ? 45.0 : 12.0, 1.0, true));
				++Boomed;
			}
			if (T > Long + 4.0)
			{
				PutAway(World, TEXT("fight"));
				Done = 2;
			}
			return false;
		}
		if (T > Long + 4.0 + WriteFor)
		{
			Next(World, EPart::Close);
		}
		return false;
	}

	// What it costs the game's thread, where the most is to be heard.
	bool Close(UWorld* World, double T)
	{
		if (Done == 0)
		{
			Stand(World, TEXT("market"));
			Done = 1;
			return false;
		}
		if (T < 30.0)
		{
			return false;
		}
		FApp::SetUseFixedTimeStep(false);
		constexpr int32 Times = 300;
		const double T0 = FPlatformTime::Seconds();
		for (int32 I = 0; I < Times; ++I)
		{
			City->Tick(1.f / 60.f);
		}
		const double T1 = FPlatformTime::Seconds();
		for (int32 I = 0; I < Times; ++I)
		{
			Sounds->Tick(1.f / 60.f);
		}
		const double T2 = FPlatformTime::Seconds();
		Test->AddInfo(FString::Printf(TEXT("COST %s: the city %.3f ms a frame with %d voices, steps, shots and the place %.3f ms"), *Level, (T1 - T0) * 1000.0 / Times,
			City->Voices(), (T2 - T1) * 1000.0 / Times));
		Test->TestTrue(TEXT("The city's life costs the game's thread under a third of a millisecond"), (T1 - T0) / Times < 0.00033);
		return true;
	}

	void Next(const UWorld* World, EPart To)
	{
		Part = To;
		Begin(World);
	}

	FAutomationTestBase* Test = nullptr;
	TArray<FStop> List;
	double For = 20.0;
	EPart Part = EPart::Stop;
	int32 Index = 0;
	int32 Done = 0;
	double Since = 0.0;
	double Written = 0.0;
	double RecordFrom = 0.0;
	bool bRecording = false;
	FString Folder, Level;
	TWeakObjectPtr<ACameraActor> Ear;
	TWeakObjectPtr<AWowCharacter> Me;
	UWowAmbienceSubsystem* City = nullptr;
	UWowSoundSubsystem* Sounds = nullptr;
	TMap<FString, TPair<int32, double>> Heard;
	TSet<int32> Counted;
	int32 Most = 0, MostPlaying = 0;
	int32 Before = 0, After = 0, Again = 0;
	bool bLooked = false;
	int32 Trying = 0;
	TArray<Wow::Ambience::Place> Tries;
	TMap<Wow::Acoustics::Place, FTransform> Spots;
	TArray<Wow::Acoustics::Place> Left;
	int32 Fired = 0, Boomed = 0;
};

IMPLEMENT_SIMPLE_AUTOMATION_TEST(FWowListenTest, "WorldOfWarriors.Listen.City",
	EAutomationTestFlags::ClientContext | EAutomationTestFlags::EngineFilter)
bool FWowListenTest::RunTest(const FString&)
{
	AddCommand(new FWowListenCommand(this));
	return true;
}

#endif
