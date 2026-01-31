/*
============================================================================
Example 41: Future/Promise Pattern
============================================================================
A Future represents a value that will be available in the future.
This pattern allows asynchronous computation with a clean interface.

THE PATTERN:
- Create a future for a computation
- Start the computation in a background thread
- Continue other work
- Eventually get() the result (blocks if not ready)
- Optionally check is_ready() without blocking

This is fundamental for async programming and task-based parallelism.

API COVERED:
- sync.Mutex - Protecting future state
- sync.Cond - Signaling completion
- thread.create_and_start() - Starting computation
- sync.cond_wait() - Waiting for result
- sync.cond_signal() - Signaling result ready
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

// ============================================================================
// FUTURE IMPLEMENTATION
// ============================================================================

// Generic future holding an int result
Future :: struct {
    value: int,
    error: bool,
    ready: bool,
    mutex: sync.Mutex,
    cond: sync.Cond,
    thread_handle: ^thread.Thread,
}

// Create a new future
future_create :: proc() -> ^Future {
    f := new(Future)
    f.ready = false
    f.error = false
    return f
}

// Destroy a future (must be called after get)
future_destroy :: proc(f: ^Future) {
    if f.thread_handle != nil {
        thread.destroy(f.thread_handle)
    }
    free(f)
}

// Set the result (called by computation thread)
future_set :: proc(f: ^Future, value: int) {
    sync.mutex_lock(&f.mutex)
    f.value = value
    f.ready = true
    sync.cond_signal(&f.cond)
    sync.mutex_unlock(&f.mutex)
}

// Set an error state
future_set_error :: proc(f: ^Future) {
    sync.mutex_lock(&f.mutex)
    f.error = true
    f.ready = true
    sync.cond_signal(&f.cond)
    sync.mutex_unlock(&f.mutex)
}

// Check if result is ready (non-blocking)
future_is_ready :: proc(f: ^Future) -> bool {
    sync.mutex_lock(&f.mutex)
    defer sync.mutex_unlock(&f.mutex)
    return f.ready
}

// Get the result (blocks until ready)
future_get :: proc(f: ^Future) -> (int, bool) {
    sync.mutex_lock(&f.mutex)
    defer sync.mutex_unlock(&f.mutex)
    
    for !f.ready {
        sync.cond_wait(&f.cond, &f.mutex)
    }
    
    // Join the computation thread
    if f.thread_handle != nil {
        thread.join(f.thread_handle)
    }
    
    return f.value, !f.error
}

// ============================================================================
// ASYNC COMPUTATION HELPERS
// ============================================================================

// Compute Fibonacci asynchronously
Fib_Data :: struct {
    n: int,
    future: ^Future,
}

fib_compute :: proc(n: int) -> int {
    if n <= 1 do return n
    return fib_compute(n - 1) + fib_compute(n - 2)
}

fib_async_proc :: proc(t: ^thread.Thread) {
    data := cast(^Fib_Data)t.data
    result := fib_compute(data.n)
    future_set(data.future, result)
}

// Start async Fibonacci computation
async_fib :: proc(n: int, data: ^Fib_Data) -> ^Future {
    f := future_create()
    data.n = n
    data.future = f
    
    t := thread.create(fib_async_proc)
    t.data = data
    f.thread_handle = t
    thread.start(t)
    
    return f
}

// Simulate a slow computation
Slow_Data :: struct {
    input: int,
    delay_ms: int,
    future: ^Future,
}

slow_compute_proc :: proc(t: ^thread.Thread) {
    data := cast(^Slow_Data)t.data
    time.sleep(time.Duration(data.delay_ms) * time.Millisecond)
    result := data.input * data.input
    future_set(data.future, result)
}

async_slow_square :: proc(n: int, delay_ms: int, data: ^Slow_Data) -> ^Future {
    f := future_create()
    data.input = n
    data.delay_ms = delay_ms
    data.future = f
    
    t := thread.create(slow_compute_proc)
    t.data = data
    f.thread_handle = t
    thread.start(t)
    
    return f
}

// ============================================================================
// MAIN - Test futures
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 41: Future/Promise Pattern")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Single Future ---")
    fmt.println()
    
    {
        data: Fib_Data
        f := async_fib(20, &data)
        
        fmt.println("Computing fib(20) asynchronously...")
        fmt.println("Doing other work while waiting...")
        
        // Simulate other work
        other_result := 0
        for i in 0..<100 {
            other_result += i
        }
        fmt.printf("Other work done: sum = %d\n", other_result)
        
        // Now get the result
        result, ok := future_get(f)
        fmt.printf("fib(20) = %d (ok: %v)\n", result, ok)
        
        future_destroy(f)
        
        if result == 6765 && ok {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 2: Multiple Futures in Parallel ---")
    fmt.println()
    
    {
        data1, data2, data3: Slow_Data
        
        start := time.now()
        
        // Start 3 computations in parallel
        f1 := async_slow_square(5, 100, &data1)
        f2 := async_slow_square(7, 100, &data2)
        f3 := async_slow_square(9, 100, &data3)
        
        fmt.println("Started 3 parallel computations (100ms each)...")
        
        // Get all results
        r1, _ := future_get(f1)
        r2, _ := future_get(f2)
        r3, _ := future_get(f3)
        
        elapsed := time.duration_milliseconds(time.since(start))
        
        fmt.printf("Results: %d, %d, %d\n", r1, r2, r3)
        fmt.printf("Total time: %d ms (sequential would be ~300ms)\n", int(elapsed))
        
        future_destroy(f1)
        future_destroy(f2)
        future_destroy(f3)
        
        // Should complete in ~100ms (parallel), not 300ms (sequential)
        if r1 == 25 && r2 == 49 && r3 == 81 && elapsed < 200 {
            fmt.println("✓ Test 2 PASSED - Parallel execution confirmed!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 3: Polling with is_ready ---")
    fmt.println()
    
    {
        data: Slow_Data
        f := async_slow_square(10, 50, &data)
        
        polls := 0
        for !future_is_ready(f) {
            polls += 1
            time.sleep(10 * time.Millisecond)
        }
        
        result, _ := future_get(f)
        fmt.printf("Polled %d times before ready\n", polls)
        fmt.printf("Result: %d\n", result)
        
        future_destroy(f)
        
        if result == 100 && polls >= 1 {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Future Pattern ---")
    fmt.println()
    fmt.println("Components:")
    fmt.println("  - Future struct: holds result, ready flag, mutex, cond")
    fmt.println("  - async_*(): starts computation, returns Future")
    fmt.println("  - future_get(): blocks until result ready")
    fmt.println("  - future_is_ready(): non-blocking check")
    fmt.println()
    fmt.println("Usage pattern:")
    fmt.println("  f := async_compute(args)")
    fmt.println("  // ... do other work ...")
    fmt.println("  result := future_get(f)")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.printf("Tests passed: %d/3\n", tests_passed)
    if tests_passed == 3 {
        fmt.println("✓ All tests PASSED!")
    } else {
        fmt.println("✗ Some tests FAILED!")
    }
    fmt.println()
    fmt.println("Example 41 completed!")
}
