# C & C++ Guardrails

Use this guardrail after the user approves C or C++. Write modern, bounds-safe C++20+ or disciplined C11/C17—never mix legacy "C with classes" patterns or unsafe buffer APIs.

## Sweet Spot

- Hard real-time systems, embedded firmware, OS kernels, device drivers, audio/video DSP, and game/graphics engines.
- Zero-overhead native libraries exposing a stable C ABI, SIMD/GPU compute kernels, and high-frequency native tooling.
- Maintaining or extending performance-critical engines (Qt desktop apps, Unreal/custom engines, LLVM/CUDA integrations) where native C/C++ SDKs are primary.

## Skip When

- Internet-facing CRUD web APIs, SaaS apps, or business services without hardware or legacy C/C++ constraints (use Go, C#, Java/Kotlin, Ruby, or PHP).
- Greenfield systems tools where memory safety is critical and Rust toolchain support exists (evaluate Rust first).
- Rapid ML/data exploration (use Python) or browser UIs (use TypeScript).

## Common AI Anti-Patterns

1. **Writing "C with classes" in C++ (raw `new`/`delete`, `malloc`, C-style arrays) -> Use RAII, value semantics, and modern C++20+ types.**
   Prefer stack values, `std::unique_ptr` for single ownership, `std::vector`, `std::string_view`, `std::span`, and `constexpr`. Avoid `std::shared_ptr` unless ownership is genuinely shared across independent lifetimes.

2. **C-style casts, `using namespace std;` in headers, and missing `const` -> Keep types, headers, and const-correctness strict.**
   Use `static_cast`/explicit casts, qualify `std::` in headers, protect headers with include guards or `#pragma once`, and mark non-mutating methods and views `const`.

3. **Leaking resources or skipping error checks in C -> Enforce explicit ownership and single-exit cleanup.**
   Pair every allocation or handle with a clear `init`/`destroy` owner or a single-exit `goto cleanup;` block. Check every `malloc`, `calloc`, `fopen`, and system-call return value before dereferencing.

4. **Unbounded C string/buffer functions (`gets`, `strcpy`, `strcat`, `sprintf`) -> Use bounded operations with explicit lengths.**
   Pass `(ptr, len)` pairs across interfaces and use `snprintf`, `memcpy` with verified bounds, or fixed-capacity structs; never assume NUL termination on untrusted external buffers.

5. **Platform-dependent `int`/`long` on wire formats, files, or hardware registers -> Use fixed-width integer types.**
   Use `uint8_t`, `uint32_t`, `int64_t` (`<stdint.h>` / `<cstdint>`) for binary protocols and hardware layouts, and `size_t` for memory sizes and array indexing.

6. **Undefined behavior traps (uninitialized variables, signed overflow, dangling views) -> Initialize at declaration and respect lifetimes.**
   Initialize all locals and struct fields explicitly, avoid returning `std::string_view`/`std::span` to temporaries, and treat sanitizer findings as blocking bugs.

7. **Global CMake hacks (`include_directories`, `file(GLOB)`) or bloated builds for tiny C tools -> Use target-based CMake or a minimal `Makefile`.**
   In CMake, declare sources explicitly and scope flags via `target_include_directories` and `target_compile_options`; for small single-binary C tools, a clean `Makefile` is sufficient.

## Idiomatic Layout & Minimal Tooling

```text
<project>/
├── CMakeLists.txt         # Target-based CMake (or Makefile for small C utilities)
├── include/<pkg>/         # Public headers with minimal transitive includes
├── src/                   # Implementation files (.c / .cpp)
└── tests/                 # CTest + Catch2 / GoogleTest (C++) or focused C test harness
```

- **Minimal tooling:** Target C++20+ (`-std=c++20`) or C11/C17 (`-std=c17`), keep external dependencies narrow, and avoid pulling Boost when C++20 stdlib (`std::span`, `std::format`, `std::filesystem`, `std::optional`) already covers the feature.
- **Scale fit:** For small single-binary C utilities, a minimal `Makefile` + `src/` beats complex CMake setups; for CMake builds, enable `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON` so static analyzers resolve headers accurately.

## Compiler & Verification Loop

Build and test on the host with strict warnings and sanitizers enabled before finishing:

```sh
# GCC/Clang (single-config generators such as Ninja/Make)
cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug -DCMAKE_EXPORT_COMPILE_COMMANDS=ON \
  -DCMAKE_CXX_FLAGS="-Wall -Wextra -Wpedantic -fsanitize=address,undefined" \
  -DCMAKE_EXE_LINKER_FLAGS="-fsanitize=address,undefined"
cmake --build build
ctest --test-dir build --output-on-failure
```

- For C projects, pass the same warning and sanitizer flags via `CMAKE_C_FLAGS` and `CMAKE_EXE_LINKER_FLAGS` (or `CFLAGS`/`LDFLAGS` in a `Makefile`); on MSVC use `/W4` and `/fsanitize=address` where supported, and for multi-config generators (Visual Studio / Xcode) pass `--config Debug` to `cmake --build` and `-C Debug` to `ctest`.
- Enable ASan/UBSan on host debug/test builds (omit sanitizers on bare-metal/embedded cross-compile targets where runtime sanitizer support is unavailable).
- Run `clang-format` and `clang-tidy` when configured in the repository, and resolve all compiler warnings and sanitizer reports.
