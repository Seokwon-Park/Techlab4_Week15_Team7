#pragma once

#include "UObject/Object.h"
#include "UObject/UObjectArray.h"

// 오브젝트를 소유하지 않고 가리키는 포인터. UE의 FWeakObjectPtr.
//
// 가리키던 오브젝트가 지워지면 Get()이 nullptr를 돌려준다. 같은 주소에 새 오브젝트가
// 들어와도 세대 번호가 달라서 헷갈리지 않는다. 조회는 배열 접근 한 번이다.
//
// 다른 오브젝트가 소유한 대상(카메라 대상, 추적 대상, 스크립트가 들고 있는 액터)을
// 가리킬 때 쓴다. 자기가 소유한 하위 오브젝트에는 쓰지 않아도 된다.
struct FWeakObjectPtr
{
	static constexpr int32 InvalidIndex = -1;

	FWeakObjectPtr() = default;
	FWeakObjectPtr(const UObject* Object) { Set(Object); }

	void Set(const UObject* Object)
	{
		if (Object)
		{
			ObjectIndex = Object->GetInternalIndex();
			ObjectSerial = GUObjectArray.GetSerial(ObjectIndex);
		}
		else
		{
			Reset();
		}
	}

	void Reset()
	{
		ObjectIndex = InvalidIndex;
		ObjectSerial = 0;
	}

	UObject* Get() const
	{
		return ObjectIndex == InvalidIndex ? nullptr : GUObjectArray.GetObject(ObjectIndex, ObjectSerial);
	}

	bool IsValid() const { return Get() != nullptr; }

	// 한 번도 오브젝트를 가리키지 않았으면 true (지워진 오브젝트를 가리키는 경우와 구분)
	bool IsExplicitlyNull() const { return ObjectIndex == InvalidIndex; }

	bool operator==(const FWeakObjectPtr& Other) const
	{
		return ObjectIndex == Other.ObjectIndex && ObjectSerial == Other.ObjectSerial;
	}
	bool operator!=(const FWeakObjectPtr& Other) const { return !(*this == Other); }

private:
	int32 ObjectIndex = InvalidIndex;
	int32 ObjectSerial = 0;
};

template <typename T>
struct TWeakObjectPtr
{
	TWeakObjectPtr() = default;
	TWeakObjectPtr(T* Object) : Weak(Object) {}

	TWeakObjectPtr& operator=(T* Object)
	{
		Weak.Set(Object);
		return *this;
	}

	T* Get() const { return static_cast<T*>(Weak.Get()); }
	T* operator->() const { return Get(); }
	explicit operator bool() const { return Get() != nullptr; }

	bool IsValid() const { return Get() != nullptr; }
	void Reset() { Weak.Reset(); }

	bool operator==(const TWeakObjectPtr& Other) const { return Weak == Other.Weak; }
	bool operator!=(const TWeakObjectPtr& Other) const { return Weak != Other.Weak; }

	// 원시 포인터와는 Get() 결과로 비교한다. 지워진 대상을 가리키면 nullptr와 같다.
	friend bool operator==(const TWeakObjectPtr& Lhs, const T* Rhs) { return Lhs.Get() == Rhs; }
	friend bool operator==(const T* Lhs, const TWeakObjectPtr& Rhs) { return Lhs == Rhs.Get(); }
	friend bool operator!=(const TWeakObjectPtr& Lhs, const T* Rhs) { return Lhs.Get() != Rhs; }
	friend bool operator!=(const T* Lhs, const TWeakObjectPtr& Rhs) { return Lhs != Rhs.Get(); }
	friend bool operator==(const TWeakObjectPtr& Lhs, std::nullptr_t) { return Lhs.Get() == nullptr; }
	friend bool operator!=(const TWeakObjectPtr& Lhs, std::nullptr_t) { return Lhs.Get() != nullptr; }

private:
	FWeakObjectPtr Weak;
};
