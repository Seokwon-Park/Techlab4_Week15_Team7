#pragma once

#include "Core/Types.h"
#include "Containers/Array.h"

class UObject;

// 살아 있는 모든 UObject의 목록. UE의 FUObjectArray.
//
// 슬롯 번호는 오브젝트가 살아 있는 동안 바뀌지 않는다. 지운 슬롯은 비워 두고(nullptr)
// 다음 오브젝트가 재사용한다. 슬롯마다 세대 번호(Serial)를 두어, 슬롯이 재사용되면 값이 바뀐다.
// FWeakObjectPtr는 (슬롯, 세대)를 기억해 두었다가 둘 다 맞을 때만 오브젝트를 돌려준다.
//
// 순회하면 빈 슬롯이 nullptr로 나온다. 순회하는 쪽에서 nullptr를 건너뛴다.
class FUObjectArray
{
public:
	// 슬롯을 하나 배정하고 번호를 돌려준다.
	int32 AllocateIndex(UObject* Object)
	{
		int32 Index;
		if (FreeIndices.Num() > 0)
		{
			Index = FreeIndices[FreeIndices.Num() - 1];
			FreeIndices.RemoveLast();
			Objects[Index] = Object;
		}
		else
		{
			Index = static_cast<int32>(Objects.Add(Object));
			Serials.Add(1);
		}
		++NumAlive;
		return Index;
	}

	// 슬롯을 비우고 세대를 올린다. 이 슬롯을 가리키던 약한 포인터는 모두 무효가 된다.
	void FreeIndex(int32 Index)
	{
		if (!IsValidSlot(Index) || Objects[Index] == nullptr)
		{
			return;
		}
		Objects[Index] = nullptr;
		++Serials[Index];
		FreeIndices.Add(Index);
		--NumAlive;
	}

	// 슬롯이 아직 같은 세대의 오브젝트를 담고 있으면 그 오브젝트, 아니면 nullptr.
	UObject* GetObject(int32 Index, int32 Serial) const
	{
		if (!IsValidSlot(Index) || Serials[Index] != Serial)
		{
			return nullptr;
		}
		return Objects[Index];
	}

	int32 GetSerial(int32 Index) const { return IsValidSlot(Index) ? Serials[Index] : 0; }

	// 빈 슬롯을 포함한 슬롯 수. 순회 상한으로 쓴다.
	int32 Num() const { return static_cast<int32>(Objects.Num()); }
	// 살아 있는 오브젝트 수
	int32 NumAliveObjects() const { return NumAlive; }

	UObject* operator[](int32 Index) const { return Objects[Index]; }

	auto begin() { return Objects.begin(); }
	auto end() { return Objects.end(); }
	auto begin() const { return Objects.begin(); }
	auto end() const { return Objects.end(); }

private:
	bool IsValidSlot(int32 Index) const { return Index >= 0 && Index < static_cast<int32>(Objects.Num()); }

	TArray<UObject*> Objects;
	TArray<int32> Serials;
	TArray<int32> FreeIndices;
	int32 NumAlive = 0;
};

extern FUObjectArray GUObjectArray;
