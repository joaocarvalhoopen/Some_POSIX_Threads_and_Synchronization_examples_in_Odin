/*
    Example 15: Thread-Safe Counter - Proper Counter Implementation
    ================================================================
    
    This example shows how to implement a proper thread-safe counter
    using various synchronization techniques.
    
    KEY CONCEPTS:
    -------------
    1. Mutex-protected counter
    2. Atomic counter operations
    3. Counter with statistics
    4. Performance comparison
    
    APPROACHES:
    -----------
    1. Mutex: Most flexible, works for any data type
    2. Atomic: Fastest for simple integer operations
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// APPROACH 1: Mutex-Protected Counter
// ============================================================================
Mutex_Counter :: struct {
    value: int,
    mutex: sync.Mutex,
}

mutex_counter_increment :: proc(c: ^Mutex_Counter) {
    if sync.guard(&c.mutex) {
        c.value += 1
    }
}

mutex_counter_decrement :: proc(c: ^Mutex_Counter) {
    if sync.guard(&c.mutex) {
        c.value -= 1
    }
}

mutex_counter_get :: proc(c: ^Mutex_Counter) -> int {
    if sync.guard(&c.mutex) {
        return c.value
    }
    return 0
}

mutex_counter_add :: proc(c: ^Mutex_Counter, n: int) {
    if sync.guard(&c.mutex) {
        c.value += n
    }
}

// ============================================================================
// APPROACH 2: Atomic Counter
// ============================================================================
Atomic_Counter :: struct {
    value: int,
}

atomic_counter_increment :: proc(c: ^Atomic_Counter) {
    sync.atomic_add(&c.value, 1)
}

atomic_counter_decrement :: proc(c: ^Atomic_Counter) {
    sync.atomic_sub(&c.value, 1)
}

atomic_counter_get :: proc(c: ^Atomic_Counter) -> int {
    return sync.atomic_load(&c.value)
}

atomic_counter_add :: proc(c: ^Atomic_Counter, n: int) {
    sync.atomic_add(&c.value, n)
}

// ============================================================================
// APPROACH 3: Counter with Statistics
// ============================================================================
Stats_Counter :: struct {
    value:        int,
    increments:   int,
    decrements:   int,
    max_value:    int,
    min_value:    int,
    mutex:        sync.Mutex,
}

stats_counter_init :: proc(c: ^Stats_Counter) {
    c.value = 0
    c.increments = 0
    c.decrements = 0
    c.max_value = 0
    c.min_value = 0
}

stats_counter_increment :: proc(c: ^Stats_Counter) {
    if sync.guard(&c.mutex) {
        c.value += 1
        c.increments += 1
        if c.value > c.max_value do c.max_value = c.value
    }
}

stats_counter_decrement :: proc(c: ^Stats_Counter) {
    if sync.guard(&c.mutex) {
        c.value -= 1
        c.decrements += 1
        if c.value < c.min_value do c.min_value = c.value
    }
}

stats_counter_get_stats :: proc(c: ^Stats_Counter) -> (value, incs, decs, max_val, min_val: int) {
    if sync.guard(&c.mutex) {
        return c.value, c.increments, c.decrements, c.max_value, c.min_value
    }
    return 0, 0, 0, 0, 0
}

// ============================================================================
// TEST PROCEDURES
// ============================================================================
NUM_THREADS :: 4
ITERATIONS :: 10000

mutex_worker :: proc(t: ^thread.Thread) {
    c := cast(^Mutex_Counter)t.data
    for _ in 0..<ITERATIONS {
        mutex_counter_increment(c)
    }
}

atomic_worker :: proc(t: ^thread.Thread) {
    c := cast(^Atomic_Counter)t.data
    for _ in 0..<ITERATIONS {
        atomic_counter_increment(c)
    }
}

stats_worker :: proc(t: ^thread.Thread) {
    c := cast(^Stats_Counter)t.data
    action := t.user_index  // 0 = increment, 1 = decrement
    
    for _ in 0..<ITERATIONS {
        if action == 0 {
            stats_counter_increment(c)
        } else {
            stats_counter_decrement(c)
        }
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 15: Thread-Safe Counter - Proper Implementation")
    fmt.println("============================================================")
    fmt.println()
    
    expected := NUM_THREADS * ITERATIONS
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Mutex Counter
    // ========================================================================
    fmt.println("--- Test 1: Mutex-Protected Counter ---")
    fmt.println()
    
    {
        counter := Mutex_Counter{value = 0}
        threads: [NUM_THREADS]^thread.Thread
        
        start := time.now()
        
        for i in 0..<NUM_THREADS {
            threads[i] = thread.create(mutex_worker)
            threads[i].data = &counter
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        elapsed := time.diff(start, time.now())
        final := mutex_counter_get(&counter)
        
        fmt.printf("Final value: %d (expected: %d)\n", final, expected)
        fmt.printf("Time: %v\n", elapsed)
        
        if final == expected {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Atomic Counter
    // ========================================================================
    fmt.println("--- Test 2: Atomic Counter ---")
    fmt.println()
    
    {
        counter := Atomic_Counter{value = 0}
        threads: [NUM_THREADS]^thread.Thread
        
        start := time.now()
        
        for i in 0..<NUM_THREADS {
            threads[i] = thread.create(atomic_worker)
            threads[i].data = &counter
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        elapsed := time.diff(start, time.now())
        final := atomic_counter_get(&counter)
        
        fmt.printf("Final value: %d (expected: %d)\n", final, expected)
        fmt.printf("Time: %v\n", elapsed)
        
        if final == expected {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Counter with Statistics
    // ========================================================================
    fmt.println("--- Test 3: Counter with Statistics ---")
    fmt.println()
    
    {
        counter: Stats_Counter
        stats_counter_init(&counter)
        
        threads: [4]^thread.Thread
        
        // 2 incrementers, 2 decrementers
        for i in 0..<4 {
            threads[i] = thread.create(stats_worker)
            threads[i].data = &counter
            threads[i].user_index = i % 2  // 0=inc, 1=dec
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        value, incs, decs, max_val, min_val := stats_counter_get_stats(&counter)
        
        fmt.printf("Final value: %d\n", value)
        fmt.printf("Increments: %d, Decrements: %d\n", incs, decs)
        fmt.printf("Max value: %d, Min value: %d\n", max_val, min_val)
        
        // 2 threads increment, 2 decrement, each ITERATIONS times
        expected_incs := 2 * ITERATIONS
        expected_decs := 2 * ITERATIONS
        
        if incs == expected_incs && decs == expected_decs && value == 0 {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // COMPARISON
    // ========================================================================
    fmt.println("--- Approach Comparison ---")
    fmt.println()
    fmt.println("Mutex Counter:")
    fmt.println("  + Works for any data type")
    fmt.println("  + Can protect complex operations")
    fmt.println("  - More overhead (context switches)")
    fmt.println()
    fmt.println("Atomic Counter:")
    fmt.println("  + Very fast (hardware support)")
    fmt.println("  + Lock-free (no blocking)")
    fmt.println("  - Only for simple integer operations")
    fmt.println()
    fmt.println("Stats Counter:")
    fmt.println("  + Rich functionality (statistics)")
    fmt.println("  + Atomic snapshot of multiple values")
    fmt.println("  - Most overhead (but most features)")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.printf("Tests passed: %d/%d\n", tests_passed, total_tests)
    
    if tests_passed == total_tests {
        fmt.println("✓ All tests PASSED!")
    } else {
        fmt.println("✗ Some tests FAILED!")
    }
    fmt.println()
    fmt.println("Example 15 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 15: Thread-Safe Counter - Proper Implementation
    ============================================================
    
    --- Test 1: Mutex-Protected Counter ---
    
    Final value: 40000 (expected: 40000)
    Time: ...
    ✓ Test 1 PASSED
    
    --- Test 2: Atomic Counter ---
    
    Final value: 40000 (expected: 40000)
    Time: ... (usually faster than mutex)
    ✓ Test 2 PASSED
    
    --- Test 3: Counter with Statistics ---
    
    Final value: 0
    Increments: 20000, Decrements: 20000
    Max value: ..., Min value: ...
    ✓ Test 3 PASSED
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 3/3
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. Use atomic operations for simple integer counters (fastest)
    2. Use mutex when you need complex operations or multiple values
    3. sync.guard() provides automatic unlock
    4. Atomic operations are lock-free and never block
    5. Consider your needs: speed vs. features
*/
