/*
    Example 09: Mutex Basic - Introduction to Mutual Exclusion
    ===========================================================
    
    This example introduces the Mutex (Mutual Exclusion Lock) - the most
    fundamental synchronization primitive for protecting shared data.
    
    KEY CONCEPTS:
    -------------
    1. What is a Mutex and why do we need it?
    2. sync.Mutex type - Zero-initialized, ready to use
    3. sync.mutex_lock() - Acquire exclusive access
    4. sync.mutex_unlock() - Release exclusive access
    5. Critical sections - Protected code regions
    
    THE PROBLEM: RACE CONDITIONS
    ----------------------------
    When multiple threads access shared data simultaneously, and at least
    one thread modifies the data, we have a "race condition". The result
    depends on the unpredictable timing of thread execution.
    
    Example: counter = counter + 1
    - Thread A reads counter (0)
    - Thread B reads counter (0)
    - Thread A writes counter + 1 (1)
    - Thread B writes counter + 1 (1)
    - Result: 1 instead of expected 2!
    
    THE SOLUTION: MUTEX
    -------------------
    A mutex ensures that only ONE thread can execute the protected code
    (critical section) at a time. Other threads must wait.
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// SHARED DATA
// ============================================================================
// This data will be accessed by multiple threads
Shared_Counter :: struct {
    value: int,
    mutex: sync.Mutex,  // Zero-initialized = ready to use
}

NUM_THREADS :: 4
INCREMENTS_PER_THREAD :: 10000

// Global counter for demonstration
g_counter: Shared_Counter

// ============================================================================
// THREAD PROCEDURE - WITHOUT MUTEX (BUGGY!)
// ============================================================================
// This demonstrates what happens WITHOUT proper synchronization
unsafe_increment :: proc(t: ^thread.Thread) {
    counter := cast(^int)t.data
    
    for _ in 0..<INCREMENTS_PER_THREAD {
        // RACE CONDITION: Multiple threads read-modify-write simultaneously
        // This operation is NOT atomic!
        temp := counter^    // Read
        temp += 1           // Modify
        counter^ = temp     // Write
    }
}

// ============================================================================
// THREAD PROCEDURE - WITH MUTEX (CORRECT)
// ============================================================================
safe_increment :: proc(t: ^thread.Thread) {
    for _ in 0..<INCREMENTS_PER_THREAD {
        // ================================================================
        // CRITICAL SECTION BEGIN
        // ================================================================
        // mutex_lock() blocks if another thread holds the lock
        // Only ONE thread can proceed past this point at a time
        sync.mutex_lock(&g_counter.mutex)
        
        // Now we have exclusive access to the shared data
        // No other thread can be in this section simultaneously
        g_counter.value += 1
        
        // mutex_unlock() releases the lock, allowing another thread to enter
        sync.mutex_unlock(&g_counter.mutex)
        // ================================================================
        // CRITICAL SECTION END
        // ================================================================
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 09: Mutex Basic - Mutual Exclusion Locks")
    fmt.println("============================================================")
    fmt.println()
    
    expected := NUM_THREADS * INCREMENTS_PER_THREAD
    
    // ========================================================================
    // DEMONSTRATION 1: WITHOUT MUTEX (RACE CONDITION)
    // ========================================================================
    fmt.println("--- Demo 1: Counter WITHOUT Mutex (Race Condition) ---")
    fmt.println()
    fmt.printf("Expected result: %d threads × %d increments = %d\n",
               NUM_THREADS, INCREMENTS_PER_THREAD, expected)
    fmt.println()
    
    {
        unsafe_counter: int = 0
        threads: [NUM_THREADS]^thread.Thread
        
        for i in 0..<NUM_THREADS {
            threads[i] = thread.create(unsafe_increment)
            threads[i].data = &unsafe_counter
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("Actual result (no mutex): %d\n", unsafe_counter)
        
        if unsafe_counter == expected {
            fmt.println("Result: Correct (got lucky - race condition didn't manifest)")
        } else {
            fmt.printf("Result: WRONG! Lost %d increments to race conditions\n",
                       expected - unsafe_counter)
        }
        fmt.println()
        fmt.println("NOTE: Race conditions are unpredictable. Run multiple times")
        fmt.println("      to see different (wrong) results.")
    }
    fmt.println()
    
    // ========================================================================
    // DEMONSTRATION 2: WITH MUTEX (CORRECT)
    // ========================================================================
    fmt.println("--- Demo 2: Counter WITH Mutex (Correct) ---")
    fmt.println()
    
    {
        g_counter = Shared_Counter{value = 0}  // Reset
        threads: [NUM_THREADS]^thread.Thread
        
        start_time := time.now()
        
        for i in 0..<NUM_THREADS {
            threads[i] = thread.create(safe_increment)
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        elapsed := time.diff(start_time, time.now())
        
        fmt.printf("Expected: %d\n", expected)
        fmt.printf("Actual:   %d\n", g_counter.value)
        fmt.printf("Time:     %v\n", elapsed)
        
        if g_counter.value == expected {
            fmt.println("✓ Result CORRECT - Mutex prevented race conditions!")
        } else {
            fmt.println("✗ Result WRONG - This shouldn't happen with mutex!")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION: HOW MUTEX WORKS
    // ========================================================================
    fmt.println("--- How Mutex Works ---")
    fmt.println()
    fmt.println("1. Thread A calls mutex_lock()")
    fmt.println("   → Lock acquired, Thread A enters critical section")
    fmt.println()
    fmt.println("2. Thread B calls mutex_lock() (while A holds lock)")
    fmt.println("   → Thread B BLOCKS (waits)")
    fmt.println()
    fmt.println("3. Thread A calls mutex_unlock()")
    fmt.println("   → Lock released, Thread B wakes up")
    fmt.println()
    fmt.println("4. Thread B acquires lock, enters critical section")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    
    if g_counter.value == expected {
        fmt.println("✓ Mutex correctly protected shared data")
        fmt.println("✓ No increments were lost")
        fmt.println()
        fmt.println("Example 09 completed successfully!")
    } else {
        fmt.println("✗ Something went wrong!")
    }
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 09: Mutex Basic - Mutual Exclusion Locks
    ============================================================
    
    --- Demo 1: Counter WITHOUT Mutex (Race Condition) ---
    
    Expected result: 4 threads × 10000 increments = 40000
    
    Actual result (no mutex): <some number less than 40000>
    Result: WRONG! Lost <N> increments to race conditions
    
    --- Demo 2: Counter WITH Mutex (Correct) ---
    
    Expected: 40000
    Actual:   40000
    ✓ Result CORRECT - Mutex prevented race conditions!
    
    ============================================================
    TEST RESULTS
    ============================================================
    ✓ Mutex correctly protected shared data
    ✓ No increments were lost
    
    KEY TAKEAWAYS:
    ==============
    1. Race conditions cause unpredictable data corruption
    2. Mutex provides mutual exclusion - only ONE thread in critical section
    3. sync.Mutex is zero-initialized and ready to use
    4. Always pair mutex_lock() with mutex_unlock()
    5. Keep critical sections as SHORT as possible
    6. NEVER forget to unlock - it causes deadlock!
*/
