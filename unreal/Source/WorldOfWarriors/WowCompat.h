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
