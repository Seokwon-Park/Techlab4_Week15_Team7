#include "EnginePCH.h"

#include "LuaActorRef.h"

#include <sol/sol.hpp>

#include "GameFrameWork/Actor.h"
#include "Components/ActorComponent.h"
#include "Engine/World.h"
#include "Engine/Level.h"

FLuaActorRef FLuaActorRef::Make(AActor* Actor)
{
	FLuaActorRef Ref;
	if (Actor)
	{
		Ref.World = Actor->GetWorld();
		Ref.Ptr = Actor;
		Ref.Weak = Actor;
		Ref.UUID = Actor->GetUUID();
	}
	return Ref;
}

AActor* FLuaActorRef::Get() const
{
	// 슬롯 번호와 세대로 바로 찾는다. 지워졌으면 nullptr
	return Cast<AActor>(Weak.Get());
}

AActor& Deref(const FLuaActorRef& Ref)
{
	AActor* Actor = Ref.Get();
	if (!Actor)
	{
		throw sol::error(std::format("Attempt to access a destroyed or invalid actor reference: {}", Ref.UUID));
	}
	return *Actor;
}

FLuaComponentRef FLuaComponentRef::Make(UActorComponent* Component)
{
	FLuaComponentRef Ref;
	if (Component)
	{
		Ref.Owner = Component->GetOwner();
		Ref.World = Ref.Owner ? Ref.Owner->GetWorld() : nullptr;
		Ref.Ptr = Component;
		Ref.Weak = Component;
		Ref.UUID = Component->GetUUID();
	}
	return Ref;
}

UActorComponent* FLuaComponentRef::Get() const
{
	return Cast<UActorComponent>(Weak.Get());
}

UActorComponent& Deref(const FLuaComponentRef& Ref)
{
	UActorComponent* Component = Ref.Get();
	if (!Component)
	{
		throw sol::error(std::format("Attempt to access a destroyed or invalid component reference: {}", Ref.UUID));
	}
	return *Component;
}