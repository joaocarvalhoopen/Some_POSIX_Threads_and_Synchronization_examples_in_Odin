/*
    Example 06: Thread Yield - Cooperative Multitasking
    ====================================================
    
    This example explores thread.yield() in depth - when and why to use it
    for cooperative multitasking.
    
    KEY CONCEPTS:
    -------------
    1. thread.yield() - Voluntarily give up CPU time slice
    2. Cooperative vs Preemptive multitasking
    3. Avoiding CPU monopolization in tight loops
    4. Fairness in thread scheduling
    
    WHAT IS thread.yield()?
    -----------------------
    thread.yield() tells the OS scheduler: "I'm willing to give up my remaining
    CPU time slice so other threads can run." The current thread goes back to
    the ready queue and may be scheduled again immediately or later.
    
    WHEN TO USE yield():
    --------------------
    - In busy-wait loops (spin locks)
    - Long-running computations that should be fair
    - When implementing cooperative schedulers
    - To reduce CPU usage in polling loops
    
    WHEN NOT TO USE yield():
    ------------------------
    - For I/O operations (use proper blocking calls instead)
    - As a substitute for proper synchronization
    - Excessively (adds overhead)
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"
import "core:sync"

// ============================================================================
// DEMONSTRATION 1: Yield vs No-Yield Comparison
// ============================================================================
No_Yield_Data :: struct {
    counter:   int,
    running:   bool,
}

worker_no_yield :: proc(t: ^thread.Thread) {
    data := cast(^No_Yield_Data)t.data
    count := 0
    
    for sync.atomic_load(&data.running) {
        count += 1
        // No yield - this thread may monopolize a CPU core
    }
    
    sync.atomic_add(&data.counter, count)
}

worker_with_yield :: proc(t: ^thread.Thread) {
    data := cast(^No_Yield_Data)t.data
    count := 0
    
    for sync.atomic_load(&data.running) {
        count += 1
        thread.yield()  // Give other threads a chance
    }
    
    sync.atomic_add(&data.counter, count)
}

// ============================================================================
// DEMONSTRATION 2: Spin-wait with yield (CPU-friendly polling)
// ============================================================================
Spin_Wait_Data :: struct {
    flag:       bool,
    result:     int,
    spin_count: int,
}

// Bad: Busy-wait without yield (wastes CPU)
spin_wait_bad :: proc(t: ^thread.Thread) {
    data := cast(^Spin_Wait_Data)t.data
    spins := 0
    
    // Spin until flag is set (CPU-intensive!)
    for !sync.atomic_load(&data.flag) {
        spins += 1
        // Doing nothing but burning CPU cycles
    }
    
    sync.atomic_store(&data.spin_count, spins)
    sync.atomic_store(&data.result, 42)
}

// Good: Busy-wait with yield (CPU-friendly)
spin_wait_good :: proc(t: ^thread.Thread) {
    data := cast(^Spin_Wait_Data)t.data
    spins := 0
    
    // Spin until flag is set
    for !sync.atomic_load(&data.flag) {
        spins += 1
        thread.yield()  // Let other threads use the CPU
    }
    
    sync.atomic_store(&data.spin_count, spins)
    sync.atomic_store(&data.result, 42)
}

// ============================================================================
// DEMONSTRATION 3: Long computation with periodic yields
// ============================================================================
Computation_Data :: struct {
    result:       int,
    yield_period: int,  // Yield every N iterations
}

long_computation :: proc(t: ^thread.Thread) {
    data := cast(^Computation_Data)t.data
    yield_period := data.yield_period
    
    sum := 0
    for i in 0..<1_000_000 {
        sum += i
        
        // Periodically yield to be fair to other threads
        if yield_period > 0 && i % yield_period == 0 {
            thread.yield()
        }
    }
    
    data.result = sum
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 06: Thread Yield - Cooperative Multitasking")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Yield enables fair scheduling
    // ========================================================================
    fmt.println("--- Test 1: Fair Scheduling with yield() ---")
    fmt.println()
    fmt.println("Running 4 threads WITH yield() for 50ms...")
    
    {
        data := No_Yield_Data{counter = 0, running = true}
        threads: [4]^thread.Thread
        
        for i in 0..<4 {
            threads[i] = thread.create(worker_with_yield)
            threads[i].data = &data
            thread.start(threads[i])
        }
        
        time.sleep(50 * time.Millisecond)
        sync.atomic_store(&data.running, false)
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("Total iterations with yield: %d\n", data.counter)
        fmt.println("(Lower count but fairer distribution of CPU time)")
        
        if data.counter > 0 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: CPU-friendly spin-wait with yield
    // ========================================================================
    fmt.println("--- Test 2: CPU-Friendly Spin-Wait with yield() ---")
    fmt.println()
    
    {
        data := Spin_Wait_Data{flag = false, result = 0, spin_count = 0}
        
        // Start waiting thread
        waiter := thread.create(spin_wait_good)
        waiter.data = &data
        thread.start(waiter)
        
        // Let it spin for a bit
        time.sleep(10 * time.Millisecond)
        
        // Set the flag
        sync.atomic_store(&data.flag, true)
        
        // Wait for completion
        thread.join(waiter)
        thread.destroy(waiter)
        
        fmt.printf("Spin count: %d, Result: %d\n", data.spin_count, data.result)
        fmt.println("(With yield(), spins are CPU-friendly)")
        
        if data.result == 42 {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Long computation with periodic yields
    // ========================================================================
    fmt.println("--- Test 3: Long Computation with Periodic Yields ---")
    fmt.println()
    
    {
        // Run computation with different yield periods
        data_no_yield := Computation_Data{result = 0, yield_period = 0}
        data_with_yield := Computation_Data{result = 0, yield_period = 10000}
        
        start_time := time.now()
        
        t1 := thread.create(long_computation)
        t1.data = &data_no_yield
        thread.start(t1)
        thread.join(t1)
        thread.destroy(t1)
        
        time_no_yield := time.diff(start_time, time.now())
        
        start_time = time.now()
        
        t2 := thread.create(long_computation)
        t2.data = &data_with_yield
        thread.start(t2)
        thread.join(t2)
        thread.destroy(t2)
        
        time_with_yield := time.diff(start_time, time.now())
        
        fmt.println("Computing sum of 0..999999:")
        fmt.printf("  No yield:        %d (time: %v)\n", 
                   data_no_yield.result, time_no_yield)
        fmt.printf("  Yield every 10k: %d (time: %v)\n", 
                   data_with_yield.result, time_with_yield)
        fmt.println()
        fmt.println("Note: Yielding adds some overhead but improves fairness")
        
        // Both should compute the same result
        expected := 499999500000  // sum of 0..999999
        if data_no_yield.result == expected && data_with_yield.result == expected {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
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
    fmt.println("Example 06 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 06: Thread Yield - Cooperative Multitasking
    ============================================================
    
    --- Test 1: Fair Scheduling with yield() ---
    
    Running 4 threads WITH yield() for 50ms...
    Total iterations with yield: ...
    ✓ Test 1 PASSED
    
    --- Test 2: CPU-Friendly Spin-Wait with yield() ---
    
    Spin count: ..., Result: 42
    ✓ Test 2 PASSED
    
    --- Test 3: Long Computation with Periodic Yields ---
    
    Computing sum of 0..999999:
      No yield:        499999500000 (time: ...)
      Yield every 10k: 499999500000 (time: ...)
    ✓ Test 3 PASSED
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 3/3
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. yield() voluntarily gives up CPU time slice
    2. Use yield() in busy-wait loops to be CPU-friendly
    3. Use yield() in long computations for fairness
    4. yield() adds overhead - don't overuse it
    5. For I/O operations, use proper blocking calls instead of yield()
    6. yield() is a hint - the thread may run again immediately
*/
