#include "World/WowLivingNpc.h"

#include "Components/SkeletalMeshComponent.h"
#include "EngineUtils.h"
#include "Game/WowGameMode.h"
#include "Player/WowCharacter.h"
#include "Player/WowPlayerController.h"

AWowLivingNpc::AWowLivingNpc()
{
	Body = CreateDefaultSubobject<USkeletalMeshComponent>(TEXT("Body"));
	Body->SetupAttachment(GetRootComponent());
	Reach = 250.f;
}

bool AWowLivingNpc::Interact(AWowCharacter* Who)
{
	AWowPlayerController* PC = Who ? Cast<AWowPlayerController>(Who->GetController()) : nullptr;
	if (!HasAuthority() || !PC || Npc.IsNone())
	{
		return false;
	}
	// A mission's step to talk to this person is done by coming to them (the server's to say).
	if (AWowGameMode* Mode = GetWorld() ? GetWorld()->GetAuthGameMode<AWowGameMode>() : nullptr)
	{
		Mode->OnPersonUsed(Who, Npc);
	}
	PC->ClientOpenTalk(Npc);
	return true;
}

FText AWowLivingNpc::Prompt(const AWowCharacter* /*Who*/) const
{
	if (Npc.IsNone())
	{
		return FText::GetEmpty();
	}
	FFormatNamedArguments Args;
	Args.Add(TEXT("name"), NameOf(Npc));
	return FText::Format(Str(TEXT("living.talk_prompt")), Args);
}

AWowLivingNpc* AWowLivingNpc::Find(const UWorld* World, FName Id)
{
	if (!World || Id.IsNone())
	{
		return nullptr;
	}
	for (TActorIterator<AWowLivingNpc> It(World); It; ++It)
	{
		if (It->Npc == Id)
		{
			return *It;
		}
	}
	return nullptr;
}

FText AWowLivingNpc::NameOf(FName Id)
{
	return Str(*(TEXT("living.npc.") + Id.ToString()));
}
