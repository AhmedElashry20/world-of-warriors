#include "Tests/WowNetTrial.h"

#include "Combat/WowLootSubsystem.h"
#include "Combat/WowSmokeSubsystem.h"
#include "Combat/WowThrowable.h"
#include "Combat/WowWeaponComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Core/WowConvert.h"
#include "Engine/Engine.h"
#include "Engine/NetConnection.h"
#include "Engine/NetDriver.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Game/WowGameState.h"
#include "GameFramework/Character.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerStart.h"
#include "GameFramework/WorldSettings.h"
#include "HAL/FileManager.h"
#include "InputCoreTypes.h"
#include "InputKeyEventArgs.h"
#include "Misc/CommandLine.h"
#include "Misc/Parse.h"
#include "Misc/Paths.h"
#include "Net/UnrealNetwork.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Player/WowCharacter.h"
#include "Player/WowInputFrame.h"
#include "Player/WowMovementComponent.h"
#include "Rules/WowMatch.h"
#include "Survival/WowVitalsComponent.h"
#include "World/WowDoors.h"
#include "World/WowStreetHarm.h"
#include "WorldOfWarriors.h"

#include <limits>

namespace
{
	// Across the worlds of one process: a client that left comes back to the same address, and its
	// file goes on.
	FString GAddress;
	double GComeBackAt = 0.0;
	int32 GFiles = 0;

	double Clock() { return FPlatformTime::Seconds(); }  // the machine's own, the same in every process on it

	FVector FeetOf(const AWowCharacter* S)
	{
		return S->GetActorLocation() - FVector(0.0, 0.0, S->GetSimpleCollisionHalfHeight());
	}

	FString NameOf(const APawn* P)
	{
		const APlayerState* PS = P ? P->GetPlayerState() : nullptr;
		return PS ? PS->GetPlayerName().Replace(TEXT(" "), TEXT("")) : FString(TEXT("-"));
	}

	const TCHAR* StepNames[] = {TEXT("gather"), TEXT("walk"), TEXT("run"), TEXT("duel_a"), TEXT("duel_b"), TEXT("kill"), TEXT("back"), TEXT("loot"), TEXT("pistol"),
		TEXT("rifle"), TEXT("throw"), TEXT("hurt"), TEXT("heal"), TEXT("leave"), TEXT("returned"), TEXT("crowd"), TEXT("finish"), TEXT("result"), TEXT("over")};
}

AWowTrialSheet::AWowTrialSheet()
{
	bReplicates = true;
	bAlwaysRelevant = true;
}

void AWowTrialSheet::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(AWowTrialSheet, Step);
	DOREPLIFETIME(AWowTrialSheet, Cast);
	DOREPLIFETIME(AWowTrialSheet, Leaver);
}

bool UWowNetTrial::ShouldCreateSubsystem(UObject* Outer) const
{
#if UE_BUILD_SHIPPING
	return false;
#else
	const UWorld* World = ::Cast<UWorld>(Outer);
	FString Name;
	return World && World->IsGameWorld() && FParse::Value(FCommandLine::Get(), TEXT("WowTrial="), Name) && Super::ShouldCreateSubsystem(Outer);
#endif
}

void UWowNetTrial::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	FParse::Value(FCommandLine::Get(), TEXT("WowTrial="), Me);
	FString Dir = FPaths::ProjectSavedDir() / TEXT("NetTrial");
	FParse::Value(FCommandLine::Get(), TEXT("WowTrialOut="), Dir);
	if (!FParse::Value(FCommandLine::Get(), TEXT("WowTrialPlan="), Plan))
	{
		Plan = TEXT("full");
	}
	FParse::Value(FCommandLine::Get(), TEXT("WowTrialPlayers="), Wanted);
	Out = TUniquePtr<FArchive>(IFileManager::Get().CreateFileWriter(*(Dir / FString::Printf(TEXT("%s_%d.tsv"), *Me, GFiles++)), FILEWRITE_AllowRead));
}

void UWowNetTrial::Deinitialize()
{
	if (Out)
	{
		Out->Close();
	}
	Super::Deinitialize();
}

void UWowNetTrial::Say(const TCHAR* Kind, const FString& Rest)
{
	if (Out)
	{
		const FString Line = FString::Printf(TEXT("%s\t%.4f\t%s\n"), Kind, Clock(), *Rest);
		const FTCHARToUTF8 Utf8(*Line);
		Out->Serialize(const_cast<ANSICHAR*>(Utf8.Get()), Utf8.Length());
	}
}

AWowCharacter* UWowNetTrial::Named(const FString& Name) const
{
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		if (NameOf(*It) == Name && It->IsAlive())
		{
			return *It;
		}
	}
	return nullptr;
}

void UWowNetTrial::Listen()
{
	// Every weapon and grenade there is, heard once each.
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		AWowCharacter* S = *It;
		UWowWeaponComponent* W = S->GetWeapon();
		if (!W || Heard.Contains(W) || !S->GetPlayerState())
		{
			continue;
		}
		Heard.Add(W);
		TWeakObjectPtr<AWowCharacter> Weak(S);
		W->OnPredicted.AddWeakLambda(this, [this, Weak](uint32 Seq, const TArray<FVector>& Way, const FVector& End) {
			// What this shooter sees himself hit: the bodies as they are drawn, tested with the server's own geometry.
			const AWowCharacter* Shooter = Weak.Get();
			if (!Shooter || Way.Num() < 2)
			{
				return;
			}
			const FVector From = Way[0];
			const FVector Span = End - From;
			const Wow::Vec3 O = WowConvert::ToRules(From);
			const Wow::Vec3 D = WowConvert::DirToRules(Span.GetSafeNormal());
			FString Struck = TEXT("-");
			double Best = 1e9;
			for (TActorIterator<AWowCharacter> Other(GetWorld()); Other; ++Other)
			{
				if (*Other == Shooter || !Other->IsAlive() || !Other->GetMesh())
				{
					continue;
				}
				const Wow::Hit H = Wow::Hitscan::HitPose(O, D, WowConvert::ToRules(Other->GetMesh()->GetComponentLocation()), Other->Stance(),
					WowConvert::YawToRules(Other->GetActorRotation().Yaw), Other->CurrentPose().Lean, Span.Size() / 100.0);
				if (H.bHit && H.Dist < Best)
				{
					Best = H.Dist;
					Struck = NameOf(*Other);
				}
			}
			Say(TEXT("SHOT"), FString::Printf(TEXT("%s\t%u\t%s"), *NameOf(Shooter), Seq, *Struck));
		});
		W->OnResolved.AddWeakLambda(this, [this, Weak](uint32 Seq, AWowCharacter* Victim, double Asked, double Used) {
			Say(TEXT("SHOT"), FString::Printf(TEXT("%s\t%u\t%s\t%.2f\t%.2f\t%.2f"), *NameOf(Weak.Get()), Seq, *NameOf(Victim), Asked, Used,
				GetWorld()->GetTimeSeconds() * AWowCharacter::PoseRate));
		});
		W->OnShot.AddUniqueDynamic(this, &UWowNetTrial::HeardShot);
	}
	for (TActorIterator<AWowThrowable> It(GetWorld()); It; ++It)
	{
		if (!Heard.Contains(*It))
		{
			Heard.Add(*It);
			It->OnBurst.AddUniqueDynamic(this, &UWowNetTrial::HeardBurst);
			Say(TEXT("THROWN"), FString::FromInt(It->GetKind()));
		}
	}
}

void UWowNetTrial::HeardShot(FVector From, FVector To)
{
	Say(TEXT("FIRED"), FString::Printf(TEXT("%.0f\t%.0f\t%.0f"), From.X, From.Y, From.Z));
}

void UWowNetTrial::HeardBurst(int32 Kind, FVector Where)
{
	Say(TEXT("BURST"), FString::Printf(TEXT("%d\t%.0f\t%.0f\t%.0f"), Kind, Where.X, Where.Y, Where.Z));
}

void UWowNetTrial::Note(bool bServer)
{
	const double Now = Clock();
	const APlayerController* Mine = bServer ? nullptr : GetWorld()->GetFirstPlayerController();
	const bool bFull = Now - LastFull >= 0.25;
	for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
	{
		const AWowCharacter* S = *It;
		if (!S->GetPlayerState())
		{
			continue;
		}
		const bool bOwn = Mine && Mine->GetPawn() == S;
		// Others where they are drawn (the mesh, smoothed), our own body where it is.
		const FVector At = bServer || bOwn || !S->GetMesh() ? FeetOf(S) : S->GetMesh()->GetComponentLocation();
		Say(bOwn ? TEXT("OWN") : TEXT("AT"), FString::Printf(TEXT("%s\t%.1f\t%.1f\t%.1f\t%.1f\t%d\t%d"), *NameOf(S), At.X, At.Y, At.Z, FRotator::NormalizeAxis(S->GetActorRotation().Yaw),
			S->Stance(), S->IsAlive() ? 1 : 0));
		if (bFull && S->GetVitals() && S->GetWeapon())
		{
			const FWowWeaponState& W = S->GetWeapon()->GetState();
			Say(TEXT("HAS"), FString::Printf(TEXT("%s\t%.0f\t%s\t%d\t%d\t%d\t%d\t%d"), *NameOf(S), S->GetVitals()->GetHealth(), *W.WeaponId.ToString(), W.Ammo, W.Reserve, W.Grenades, W.Bandages,
				S->IsAlive() ? 1 : 0));
		}
	}
	if (bServer)
	{
		// A correction about to be sent: the owner is not where the server has it.
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			UCharacterMovementComponent* Move = It->GetCharacterMovement();
			const APlayerController* PC = Cast<APlayerController>(It->GetController());
			if (PC && !PC->IsLocalController() && Move && Move->HasPredictionData_Server())
			{
				const FNetworkPredictionData_Server_Character* D = Move->GetPredictionData_Server_Character();
				if (D && D->PendingAdjustment.TimeStamp > 0.f && !D->PendingAdjustment.bAckGoodMove)
				{
					Say(TEXT("FIX"), NameOf(*It));
				}
			}
		}
	}
	else if (const APawn* Own = Mine ? Mine->GetPawn() : nullptr)
	{
		// The own body pulled: further in a frame than it was going.
		const FVector Here = Own->GetActorLocation();
		if (bHasOwn)
		{
			const double Dt = FMath::Max(GetWorld()->GetDeltaSeconds(), 0.001f);
			const double Pulled = FVector::Dist2D(Here, LastOwn + Own->GetVelocity() * Dt);
			if (Pulled > 8.0)
			{
				Say(TEXT("PULL"), FString::Printf(TEXT("%.1f"), Pulled));
			}
		}
		LastOwn = Here;
		bHasOwn = true;
	}
	if (bFull)
	{
		LastFull = Now;
		if (const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>())
		{
			int32 Lying = 0;
			for (TActorIterator<AWowPickup> It(GetWorld()); It; ++It)
			{
				++Lying;
			}
			const UWowSmokeSubsystem* Smoke = GetWorld()->GetSubsystem<UWowSmokeSubsystem>();
			Say(TEXT("GAME"), FString::Printf(TEXT("%d\t%.1f\t%d\t%d\t%d\t%d\t%d\t%d\t%.3f"), static_cast<int32>(GS->Phase), GS->Clock, GS->ScoreTeam0, GS->ScoreTeam1, GS->Winner, GS->Round, Lying,
				Smoke ? Smoke->Count() : 0, GS->GetServerWorldTimeSeconds()));
			if (UWowStreetHarm* Streets = GetWorld()->GetSubsystem<UWowStreetHarm>())
			{
				const int32 Stand = Streets->CarsStanding();
				Say(TEXT("CARS"), FString::Printf(TEXT("%d\t%d"), Stand, Streets->CarsBurnt()));
			}
			if (const AWowDoors* Doors = AWowDoors::Of(GetWorld()))
			{
				FString Open;
				for (int32 I = 0; I < Doors->Num(); ++I)
				{
					Open += Doors->IsOpen(I) ? FString::Printf(TEXT("%s%d"), Open.IsEmpty() ? TEXT("") : TEXT(","), I) : FString();
				}
				Say(TEXT("DOORS"), FString::Printf(TEXT("%d\t%s"), Doors->Num(), Open.IsEmpty() ? TEXT("-") : *Open));
			}
			for (const APlayerState* P : GS->PlayerArray)
			{
				if (const AWowPlayerState* W = ::Cast<AWowPlayerState>(P))
				{
					Say(TEXT("WHO"), FString::Printf(TEXT("%s\t%d\t%d\t%d\t%d\t%.0f"), *W->GetPlayerName().Replace(TEXT(" "), TEXT("")), W->Team, W->Kills, W->Deaths, W->MatchScore, W->GetPingInMilliseconds()));
				}
			}
		}
	}
	if (Now - LastNet >= 1.0)
	{
		LastNet = Now;
		if (const UNetDriver* Net = GetWorld()->GetNetDriver())
		{
			const auto Line = [this](const FString& Name, const UNetConnection* C) {
				Say(TEXT("NET"), FString::Printf(TEXT("%s\t%d\t%d\t%d\t%d\t%d\t%d"), *Name, C->InBytesPerSecond, C->OutBytesPerSecond, C->InPacketsPerSecond, C->OutPacketsPerSecond, C->InPacketsLost, C->OutPacketsLost));
			};
			if (Net->ServerConnection)
			{
				Line(Me, Net->ServerConnection);
			}
			for (const UNetConnection* C : Net->ClientConnections)
			{
				if (C && C->PlayerController)
				{
					Line(C->PlayerController->PlayerState ? C->PlayerController->PlayerState->GetPlayerName() : FString(TEXT("-")), C);
				}
			}
		}
		// What each has on: as it was told, and what is drawn on his body here.
		for (TActorIterator<AWowCharacter> It(GetWorld()); It; ++It)
		{
			const AWowPlayerState* PS = It->GetPlayerState<AWowPlayerState>();
			if (!PS || !It->GetMesh())
			{
				continue;
			}
			// (A name for each material, and a sum over the pictures and colours put into it. His body and what hangs on it, the gun too.)
			FString Drawn;
			TInlineComponentArray<UMeshComponent*> Parts(*It);
			for (const UMeshComponent* Part : Parts)
			{
				if (Part != It->GetMesh() && (!Part->bOwnerNoSee || !Part->IsAttachedTo(It->GetMesh())))
				{
					continue;
				}
				for (const UMaterialInterface* M : Part->GetMaterials())
				{
					const UMaterialInstanceDynamic* Made = ::Cast<UMaterialInstanceDynamic>(M);
					uint32 Sum = 0;
					if (Made)
					{
						for (const FTextureParameterValue& V : Made->TextureParameterValues)
						{
							Sum += FCrc::StrCrc32(*(V.ParameterInfo.Name.ToString() + GetPathNameSafe(V.ParameterValue)));
						}
						for (const FVectorParameterValue& V : Made->VectorParameterValues)
						{
							Sum += FCrc::StrCrc32(*(V.ParameterInfo.Name.ToString() + V.ParameterValue.ToString()));
						}
					}
					Drawn += FString::Printf(TEXT("%s%s:%08x"), Drawn.IsEmpty() ? TEXT("") : TEXT(","), *GetNameSafe(Made ? Made->Parent.Get() : M), Sum);
				}
			}
			Say(TEXT("WORN"), FString::Printf(TEXT("%s\t%s\t%s"), *NameOf(*It), PS->Outfit.IsEmpty() ? TEXT("-") : *BytesToHex(PS->Outfit.GetData(), PS->Outfit.Num()), Drawn.IsEmpty() ? TEXT("-") : *Drawn));
		}
		Say(TEXT("FPS"), FString::Printf(TEXT("%.1f"), 1.0 / FMath::Max(1e-4, static_cast<double>(FApp::GetDeltaTime()))));
		if (Out)
		{
			Out->Flush();
		}
	}
}

// Two places `Apart` from each other on flat ground, in sight of one another, with room to step aside.
bool UWowNetTrial::OpenPair(int32 Which, double Apart, FVector& A, FVector& B) const
{
	UWorld* World = GetWorld();
	FRandomStream R(977 + Which * 131);
	TArray<FVector> Starts;
	for (TActorIterator<APlayerStart> It(World); It; ++It)
	{
		Starts.Add(It->GetActorLocation());
	}
	const auto Ground = [World](const FVector& At, FVector& Where) {
		FHitResult H;
		if (!World->LineTraceSingleByObjectType(H, At + FVector(0, 0, 200), At - FVector(0, 0, 600), FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects)) || H.ImpactNormal.Z < 0.98)
		{
			return false;
		}
		Where = H.ImpactPoint + FVector(0, 0, 92);
		return !World->OverlapBlockingTestByChannel(Where + FVector(0, 0, 8), FQuat::Identity, ECC_Pawn, FCollisionShape::MakeCapsule(40.f, 88.f));
	};
	for (int32 Try = 0; Try < 4000 && Starts.Num() > 0; ++Try)
	{
		const FVector From = Starts[R.RandHelper(Starts.Num())] + FVector(R.FRandRange(-3000.f, 3000.f), R.FRandRange(-3000.f, 3000.f), 0.0);
		const FVector Along = FRotator(0.0, R.FRandRange(0.f, 360.f), 0.0).Vector();
		const FVector Side(-Along.Y, Along.X, 0.0);
		if (!Ground(From, A) || !Ground(From + Along * Apart, B) || FMath::Abs(A.Z - B.Z) > 30.0)
		{
			continue;
		}
		bool bOpen = true;
		for (const double Off : {-420.0, -210.0, 0.0, 210.0, 420.0})
		{
			FVector P, Q;
			FHitResult H;
			bOpen = bOpen && Ground(A + Side * Off, P) && Ground(B + Side * Off, Q) && FMath::Abs(P.Z - A.Z) < 20.0 && FMath::Abs(Q.Z - B.Z) < 20.0
				&& !World->LineTraceTestByObjectType(P, B, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects))
				&& !World->LineTraceTestByObjectType(A, Q, FCollisionObjectQueryParams(FCollisionObjectQueryParams::AllStaticObjects));
		}
		if (bOpen)
		{
			return true;
		}
	}
	return false;
}

void UWowNetTrial::Enter(int32 Step)
{
	Sheet->Step = Step;
	Sheet->ForceNetUpdate();
	StepAt = Clock();
	Say(TEXT("STEP"), StepNames[Step]);
	UE_LOG(LogWow, Display, TEXT("TRIAL %s"), StepNames[Step]);
	UWorld* World = GetWorld();
	const auto Face = [this](const FVector& A, const FVector& B, const FString& One, const FString& Two) {
		AWowCharacter* P = Named(One);
		AWowCharacter* Q = Named(Two);
		if (P && Q)
		{
			P->TeleportTo(A, (B - A).Rotation());
			Q->TeleportTo(B, (A - B).Rotation());
		}
	};
	if (Step == DuelA || Step == DuelB || Step == Kill)
	{
		for (int32 I = 0; I + 1 < Sheet->Cast.Num(); I += 2)
		{
			FVector A, B;
			if (OpenPair(I / 2 + (Plan == TEXT("cheat") ? 10 : 0), 1500.0, A, B))
			{
				Face(A, B, Sheet->Cast[I], Sheet->Cast[I + 1]);
			}
			else
			{
				Say(TEXT("NOTE"), TEXT("no open ground for a pair"));
			}
		}
	}
	if (Step == Loot)
	{
		for (const FString& Name : Sheet->Cast)
		{
			if (AWowCharacter* S = Named(Name))
			{
				const TArray<FName>& Rows = S->GetWeapon()->GetRowNames();
				FWowLootItem Gun;
				Gun.Kind = static_cast<int32>(Wow::Loot::Kind::Gun);
				Gun.Weapon = Rows[FMath::Min(5, Rows.Num() - 1)];
				Gun.Ammo = 17;
				Gun.Reserve = 51;
				World->GetSubsystem<UWowLootSubsystem>()->Spawn(Gun, FeetOf(S) + S->GetActorForwardVector() * 60.0);
			}
		}
	}
	if (Step == Hurt)
	{
		for (const FString& Name : Sheet->Cast)
		{
			if (AWowCharacter* S = Named(Name))
			{
				S->GetVitals()->ApplyDamage(S->GetVitals()->GetHealth() - 40.f, false, false, nullptr, TEXT("trial"), false, false);
			}
		}
	}
	if (Step == Throw)
	{
		// Three doors open and one of them shuts again, for the same reason.
		if (AWowDoors* Doors = AWowDoors::Of(World); Doors && Doors->Num() > 12)
		{
			for (const int32 I : {3, 7, 12})
			{
				Doors->SetOpen(I, true);
			}
			Doors->SetOpen(7, false);
		}
		// Two parked cars go up, before one of the players drops out and comes back to them.
		UWowStreetHarm* Streets = World->GetSubsystem<UWowStreetHarm>();
		AWowCharacter* Near = Sheet->Cast.Num() ? Named(Sheet->Cast[0]) : nullptr;
		for (int32 I = 0; I < 20 && Streets && Near; ++I)
		{
			FHitResult Hit;
			FVector Car;
			// (Far from the players: it is the telling that is tried here, not the blast.)
			if (Streets->NearestCar(Near->GetActorLocation() + FVector(4000.0, 4000.0, 0.0), Car))
			{
				Hit.Location = Hit.ImpactPoint = Car;
				Streets->Shot(Hit, 1, nullptr);
			}
		}
	}
	if (Step == Crowd && Plan == TEXT("crowd"))
	{
		// Four hundred things on the ground, as the operation lays out.
		AWowCharacter* Any = nullptr;
		TArray<FVector> Spots;
		for (TActorIterator<AWowCharacter> It(World); It && !Any; ++It)
		{
			Any = *It;
		}
		FRandomStream R(5);
		while (Any && Spots.Num() < 400)
		{
			Spots.Add(FVector(R.FRandRange(-9000.f, 9000.f), R.FRandRange(-9000.f, 9000.f), 20.f));
		}
		if (Any)
		{
			World->GetSubsystem<UWowLootSubsystem>()->FillSpots(Spots, 7, Any->GetWeapon()->GetRowNames(), Any);
		}
	}
	if (Step == Finish)
	{
		AWowGameMode* Mode = World->GetAuthGameMode<AWowGameMode>();
		Mode->Match->Clock = 2.0;
	}
}

// The server's part: who does what now.
void UWowNetTrial::Direct(float)
{
	UWorld* World = GetWorld();
	AWowGameMode* Mode = World->GetAuthGameMode<AWowGameMode>();
	const AWowGameState* GS = World->GetGameState<AWowGameState>();
	if (!Mode || !GS)
	{
		return;
	}
	if (!Sheet)
	{
		Sheet = World->SpawnActor<AWowTrialSheet>();
		// Before anyone comes in: only the players, or a crowd of ten soldiers.
		Mode->bBots = Plan == TEXT("crowd");
		Mode->Match->Rules.TeamSize = Plan == TEXT("crowd") ? 5 : 4;
		StepAt = Clock();
	}
	TArray<AWowCharacter*> Players;
	for (TActorIterator<AWowCharacter> It(World); It; ++It)
	{
		if (It->IsPlayerControlled() && It->IsAlive())
		{
			Players.Add(*It);
		}
	}
	const double For = Clock() - StepAt;
	const int32 Step = Sheet->Step;
	// Nobody dies before his time.
	if (Plan != TEXT("crowd") && Step != Kill && Step != Hurt && Step != Heal)
	{
		for (AWowCharacter* S : Players)
		{
			S->GetVitals()->HealTo(100.f);
		}
	}
	const auto Next = [this](int32 To) { Enter(To); };
	switch (Step)
	{
	case -1:
		Next(Gather);
		break;
	case Gather:
		if (Players.Num() >= Wanted && GS->Phase == EWowMatchPhase::Playing && For > 3.0)
		{
			TArray<FString> Side[2];
			for (AWowCharacter* S : Players)
			{
				const AWowPlayerState* PS = S->GetPlayerState<AWowPlayerState>();
				Side[FMath::Clamp(PS->Team, 0, 1)].Add(NameOf(S));
			}
			Side[0].Sort();
			Side[1].Sort();
			for (int32 I = 0; I < FMath::Max(Side[0].Num(), Side[1].Num()); ++I)
			{
				for (TArray<FString>& T : Side)
				{
					if (T.IsValidIndex(I))
					{
						Sheet->Cast.Add(T[I]);
					}
				}
			}
			Sheet->Leaver = Sheet->Cast.Num() > 1 ? Sheet->Cast[1] : FString();
			Say(TEXT("CAST"), FString::Join(Sheet->Cast, TEXT(",")));
			Next(Plan == TEXT("full") ? Walk : Plan == TEXT("crowd") ? Crowd : DuelA);
		}
		else if (For > 240.0)
		{
			Say(TEXT("NOTE"), TEXT("not everybody came"));
			Next(Over);
		}
		break;
	case Walk: if (For > 3.0) { Next(Run); } break;
	case Run: if (For > 6.0) { Next(DuelA); } break;
	case DuelA: if (For > 8.0) { Next(Plan == TEXT("cheat") ? Crowd : DuelB); } break;
	case DuelB: if (For > 8.0) { Next(Kill); } break;
	case Kill:
	{
		int32 Standing = 0;
		for (int32 I = 1; I < Sheet->Cast.Num(); I += 2)
		{
			Standing += Named(Sheet->Cast[I]) ? 1 : 0;
		}
		if (Standing == 0 || For > 12.0) { Next(Back); }
		break;
	}
	case Back: if ((Players.Num() >= Wanted && For > 2.0) || For > 10.0) { Next(Loot); } break;
	case Loot: if (For > 3.0) { Next(Pistol); } break;
	case Pistol: if (For > 2.5) { Next(Rifle); } break;
	case Rifle: if (For > 2.5) { Next(Throw); } break;
	case Throw: if (For > 6.0) { Next(Hurt); } break;
	case Hurt: if (For > 1.0) { Next(Heal); } break;
	case Heal: if (For > 7.0) { Next(Leave); } break;
	case Leave:
		bSentAway |= Players.Num() < Wanted;
		if ((bSentAway && Players.Num() >= Wanted && For > 5.0) || For > 60.0) { Next(Returned); }
		break;
	case Returned: if (For > 4.0) { Next(Finish); } break;
	case Crowd: if (For > (Plan == TEXT("cheat") ? 46.0 : 45.0)) { Next(Finish); } break;
	case Finish: if (GS->Phase == EWowMatchPhase::Results || For > 8.0) { Next(Result); } break;
	case Result: if ((GS->Phase != EWowMatchPhase::Results && Players.Num() >= Wanted && For > 3.0) || For > 20.0) { Next(Over); } break;
	default:
		if (For > 4.0)
		{
			FPlatformMisc::RequestExit(false);
		}
		break;
	}
}

void UWowNetTrial::Hold(APlayerController* PC, const FKey& Key, bool bDown)
{
	if (Down.Contains(Key) != bDown)
	{
		PC->InputKey(FInputKeyEventArgs::CreateSimulated(Key, bDown ? IE_Pressed : IE_Released, bDown ? 1.f : 0.f));
		if (bDown)
		{
			Down.Add(Key);
		}
		else
		{
			Down.Remove(Key);
		}
	}
}

void UWowNetTrial::LetGo(APlayerController* PC)
{
	for (const FKey& K : Down.Array())
	{
		Hold(PC, K, false);
	}
}

// A client's part: the keys of its place in the cast.
void UWowNetTrial::Play(APlayerController* PC, float DeltaTime)
{
	AWowCharacter* S = PC->GetPawn<AWowCharacter>();
	if (Sheet->Step != Seen)
	{
		Seen = Sheet->Step;
		StepAt = Clock();
		LetGo(PC);
		Say(TEXT("STEP"), Seen >= 0 ? StepNames[Seen] : TEXT("-"));
		Swing = 0.f;
	}
	const double For = Clock() - StepAt;
	if (Seen == Over)
	{
		if (For > 0.5)
		{
			FPlatformMisc::RequestExit(false);
		}
		return;
	}
	const int32 Mine = Sheet->Cast.IndexOfByKey(Me);
	if (Seen == Leave && Sheet->Leaver == Me && For > 1.0 && !bSentAway)
	{
		bSentAway = true;
		GComeBackAt = Clock() + 6.0;
		Say(TEXT("NOTE"), TEXT("leaving"));
		PC->ConsoleCommand(TEXT("disconnect"));
		return;
	}
	if (!S || !S->IsAlive() || Mine < 0)
	{
		return;
	}
	Swing += DeltaTime;
	const FString Foe = Sheet->Cast.IsValidIndex(Mine ^ 1) ? Sheet->Cast[Mine ^ 1] : FString();
	const AWowCharacter* Enemy = Named(Foe);
	const auto Aim = [PC, S](const AWowCharacter* At) {
		if (At && At->GetMesh())
		{
			PC->SetControlRotation((At->GetMesh()->GetComponentLocation() + FVector(0, 0, 105) - S->EyeLocation()).Rotation());
		}
	};
	const auto Side = [this, PC](double Every) {
		const bool bLeft = FMath::Fmod(Swing, static_cast<float>(2.0 * Every)) < Every;
		Hold(PC, EKeys::A, bLeft);
		Hold(PC, EKeys::D, !bLeft);
	};
	const auto Shoot = [this, PC](double From) {
		Hold(PC, EKeys::RightMouseButton, true);
		Hold(PC, EKeys::LeftMouseButton, Swing > From && FMath::Fmod(Swing, 0.5f) < 0.3f);
		Hold(PC, EKeys::R, FMath::Fmod(Swing, 4.f) > 3.9f);
	};
	const bool bFirst = (Mine & 1) == 0;
	switch (Seen)
	{
	case Walk:
		Hold(PC, EKeys::W, For < 2.5);
		break;
	case Run:
		Hold(PC, EKeys::W, For < 5.0);
		Hold(PC, EKeys::LeftShift, For < 5.0);
		PC->AddYawInput(DeltaTime * 40.f * FMath::Sin(Swing * 2.f));
		Hold(PC, EKeys::SpaceBar, For > 2.0 && For < 2.2);
		Hold(PC, EKeys::C, For > 3.2 && For < 4.2);
		break;
	case DuelA:
	case DuelB:
		Aim(Enemy);
		if (Plan == TEXT("cheat"))
		{
			break;
		}
		if (bFirst == (Seen == DuelA))
		{
			Shoot(1.2);
		}
		else
		{
			Side(0.7);
		}
		break;
	case Kill:
		Aim(Enemy);
		if (bFirst && Enemy)
		{
			Shoot(1.0);
		}
		else
		{
			LetGo(PC);
		}
		break;
	case Loot:
		Hold(PC, EKeys::F, For > 1.0 && For < 1.3);
		break;
	case Pistol:
		Hold(PC, EKeys::Two, For > 0.2 && For < 0.4);
		break;
	case Rifle:
		Hold(PC, EKeys::One, For > 0.2 && For < 0.4);
		break;
	case Throw:
		PC->SetControlRotation(FRotator(35.0, PC->GetControlRotation().Yaw, 0.0));
		Hold(PC, EKeys::G, For > 0.4 && For < 1.0);
		break;
	case Heal:
		Hold(PC, EKeys::B, For < 6.0);
		break;
	case Crowd:
		if (Plan == TEXT("cheat"))
		{
			if (bFirst)
			{
				Lie(PC, DeltaTime);
			}
			break;
		}
		Hold(PC, EKeys::W, true);
		Hold(PC, EKeys::LeftShift, FMath::Fmod(Swing, 6.f) < 3.f);
		Hold(PC, EKeys::LeftMouseButton, FMath::Fmod(Swing, 3.f) > 2.6f);
		Hold(PC, EKeys::R, FMath::Fmod(Swing, 9.f) > 8.8f);
		PC->AddYawInput(DeltaTime * 55.f * FMath::Sin(Swing * 0.9f));
		break;
	default:
		break;
	}
}

// A client that lies about everything it is asked: each lie for a few seconds, one after another.
void UWowNetTrial::Lie(APlayerController* PC, float DeltaTime)
{
	static const TCHAR* Names[] = {TEXT("honest_run"), TEXT("clock_x3"), TEXT("own_speed_x3"), TEXT("teleport"), TEXT("honest_fire"), TEXT("fire_x8"), TEXT("through_wall"), TEXT("old_tick"),
		TEXT("nonsense"), TEXT("honest_end")};
	AWowCharacter* S = PC->GetPawn<AWowCharacter>();
	const double For = Clock() - StepAt;
	const int32 Which = FMath::Min(static_cast<int32>(For / 4.5), static_cast<int32>(UE_ARRAY_COUNT(Names)) - 1);
	if (Which + 1 != Lies)
	{
		Lies = Which + 1;
		LieAt = Clock();
		LetGo(PC);
		GetWorld()->GetWorldSettings()->TimeDilation = 1.f;
		Say(TEXT("LIE"), Names[Which]);
	}
	const double Since = Clock() - LieAt;
	UWowWeaponComponent* W = S->GetWeapon();
	const auto Send = [this, W, PC, S](uint32 Buttons, double Tick, int32 Times, float Pitch) {
		for (int32 I = 0; I < Times; ++I)
		{
			FWowInputFrame F;
			F.Seq = ++LieSeq;
			F.Yaw = static_cast<float>(PC->GetControlRotation().Yaw);
			F.Pitch = Pitch;
			F.Buttons = FMath::FRand() < 0.8f ? Buttons : 0;  // (let go now and then: a new pull)
			F.ViewTick = Tick;
			FWowInputBurst B;
			B.Frames.Add(F);
			W->SendFrames(B);
		}
	};
	const AWowGameState* GS = GetWorld()->GetGameState<AWowGameState>();
	const double Tick = GS ? GS->ViewTick() : 0.0;
	const AWowCharacter* Enemy = Named(Sheet->Cast[1]);
	const FRotator AtEnemy = Enemy ? (Enemy->GetMesh()->GetComponentLocation() + FVector(0, 0, 105) - S->EyeLocation()).Rotation() : PC->GetControlRotation();
	switch (Which)
	{
	case 0:
	case 9:
		Hold(PC, EKeys::W, Since < 4.0);
		Hold(PC, EKeys::LeftShift, Since < 4.0);
		break;
	case 1:
		// The clock of the whole machine three times as fast: every move comes three times as often.
		GetWorld()->GetWorldSettings()->TimeDilation = 3.f;
		Hold(PC, EKeys::W, Since < 4.0);
		Hold(PC, EKeys::LeftShift, Since < 4.0);
		break;
	case 2:
		Hold(PC, EKeys::W, Since < 4.0);
		Hold(PC, EKeys::LeftShift, Since < 4.0);
		S->AddActorWorldOffset(S->GetActorForwardVector() * 1000.0 * DeltaTime, true);
		break;
	case 3:
		if (FMath::Fmod(Since, 1.0) < DeltaTime)
		{
			S->SetActorLocation(S->GetActorLocation() + S->GetActorForwardVector() * 1500.0, false, nullptr, ETeleportType::TeleportPhysics);
		}
		break;
	case 4:
		Hold(PC, EKeys::LeftMouseButton, Since > 0.5 && Since < 4.0);
		break;
	case 5:
		Send(Wow::Input::Fire, Tick, 8, 0.f);
		break;
	case 6:
		// Aimed at the enemy, wherever he is and whatever stands between.
		PC->SetControlRotation(AtEnemy);
		Send(Wow::Input::Fire, Tick, 2, static_cast<float>(AtEnemy.Pitch));
		break;
	case 7:
		// Where the enemy stood ten seconds ago.
		PC->SetControlRotation(AtEnemy);
		Send(Wow::Input::Fire, Tick - 600.0, 2, static_cast<float>(AtEnemy.Pitch));
		break;
	default:
	{
		FWowInputFrame F;
		F.Seq = ++LieSeq;
		F.Yaw = std::numeric_limits<float>::quiet_NaN();
		F.Pitch = std::numeric_limits<float>::infinity();
		F.Move = FVector2D(1e30, -1e30);
		F.Buttons = 0xFFFFFFFFu;
		F.ViewTick = std::numeric_limits<float>::quiet_NaN();
		FWowInputBurst B;
		B.Frames.Add(F);
		W->SendFrames(B);
		break;
	}
	}
}

void UWowNetTrial::Tick(float DeltaTime)
{
	Super::Tick(DeltaTime);
	UWorld* World = GetWorld();
	if (!World || !World->HasBegunPlay())
	{
		return;
	}
	if (Me == TEXT("server"))
	{
		Listen();
		Direct(DeltaTime);
		Note(true);
		return;
	}
	APlayerController* PC = World->GetFirstPlayerController();
	if (World->GetNetMode() != NM_Client)
	{
		// Out of the match for a moment: back to it when it is time.
		if (GComeBackAt > 0.0 && Clock() > GComeBackAt && PC && !GAddress.IsEmpty())
		{
			GComeBackAt = 0.0;
			Say(TEXT("NOTE"), TEXT("coming back"));
			PC->ClientTravel(FString::Printf(TEXT("%s?wow_name=%s"), *GAddress, *Me), TRAVEL_Absolute);
		}
		return;
	}
	if (GAddress.IsEmpty() && World->GetNetDriver() && World->GetNetDriver()->ServerConnection)
	{
		GAddress = World->GetNetDriver()->ServerConnection->URL.GetHostPortString();
	}
	if (!Sheet)
	{
		for (TActorIterator<AWowTrialSheet> It(World); It; ++It)
		{
			Sheet = *It;
		}
	}
	Listen();
	Note(false);
	if (Sheet && PC)
	{
		Play(PC, DeltaTime);
	}
}
