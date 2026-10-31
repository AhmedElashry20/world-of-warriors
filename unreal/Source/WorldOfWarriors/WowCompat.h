#pragma once

// Builds on Unreal Engine 4.27 (the owner's Mac, 2026-11-01: docs/DECISIONS.md) and on 5.x: the few
// engine names that differ between them. Kept small: plain pointers (not TObjectPtr) and FVector2D
// (not FVector2f) are used everywhere, which both engines read.

#include "Runtime/Launch/Resources/Version.h"
#include "Containers/Ticker.h"

#if ENGINE_MAJOR_VERSION >= 5
using FWowTicker = FTSTicker;
using FWowTickHandle = FTSTicker::FDelegateHandle;
#else
using FWowTicker = FTicker;
using FWowTickHandle = FDelegateHandle;
#endif

// A Niagara position parameter: SetVariablePosition on 5.x (large-world positions), a plain vector on
// 4.27. (Templated so this header needs no Niagara include: N is UNiagaraComponent.)
template <typename N>
inline void WowSetNiagaraPosition(N* System, FName Name, const FVector& At)
{
#if ENGINE_MAJOR_VERSION >= 5
	System->SetVariablePosition(Name, At);
#else
	System->SetVariableVec3(Name, At);
#endif
}
