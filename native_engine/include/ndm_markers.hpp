#pragma once

// Source-only analogue of the Kotlin HeavyCall marker. It documents calls
// that may block without changing runtime behavior or the public ABI.
#define NDM_HEAVY_CALL
