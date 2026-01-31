/*
    Example 14: Race Condition Demo - Understanding Data Races
    ===========================================================
    
    This example demonstrates race conditions in detail - what they are,
    how they manifest, and why they're dangerous.
    
    KEY CONCEPTS:
    -------------
    1. What is a race condition?
    2. How race conditions corrupt data
    3. Why they're hard to detect (non-deterministic)
    4. Visual demonstration of the problem
    5. The fix: proper synchronization
    
    WHAT IS A RACE CONDITION?
    -------------------------
    A race condition occurs when:
    - Two or more threads access shared data
    - At least one thread modifies the data
    - There's no synchronization between accesses
    
    The "race" is between threads - whoever accesses first "wins",
    but the order is unpredictable, leading to inconsistent results.
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// Number of threads and iterations
NUM_THREADS :: 8
ITERATIONS :: 1000

// ============================================================================
// GLOBAL COUNTERS FOR TESTING
// ============================================================================
Unsafe_Counter :: struct {
    value: int,
}

Safe_Counter :: struct {
    value: int,
    mutex: sync.Mutex,
}

g_unsafe: Unsafe_Counter
g_safe: Safe_Counter

// ============================================================================
// UNSAFE INCREMENT - RACE CONDITION!
// ============================================================================
/*
    Why is counter += 1 NOT atomic?
    
    What we write:    counter += 1
    
    What CPU executes (3 steps):
    1. LOAD:  Read counter from memory into register
    2. ADD:   Add 1 to the register
    3. STORE: Write register back to memory
    
    Race scenario with 2 threads:
    
    Time | Thread A          | Thread B          | Memory
    -----|-------------------|-------------------|--------
      1  | LOAD (gets 5)     |                   | 5
      2  |                   | LOAD (gets 5)     | 5
      3  | ADD (reg = 6)     |                   | 5
      4  |                   | ADD (reg = 6)     | 5
      5  | STORE (writes 6)  |                   | 6
      6  |                   | STORE (writes 6)  | 6
    
    Expected: 7 (5 + 1 + 1)
    Actual:   6 (one increment was lost!)
*/
unsafe_increment :: proc(t: ^thread.Thread) {
    for _ in 0..<ITERATIONS {
        // RACE CONDITION: Not atomic!
        g_unsafe.value += 1
    }
}

// ============================================================================
// SAFE INCREMENT - WITH MUTEX
// ============================================================================
safe_increment :: proc(t: ^thread.Thread) {
    for _ in 0..<ITERATIONS {
        sync.mutex_lock(&g_safe.mutex)
        g_safe.value += 1
        sync.mutex_unlock(&g_safe.mutex)
    }
}

// ============================================================================
// ANOTHER RACE: Check-Then-Act
// ============================================================================
/*
    Check-then-act race condition:
    
    if balance >= amount {     // CHECK
        balance -= amount      // ACT
    }
    
    Race scenario:
    Thread A: CHECK (balance=100 >= 100? YES)
    Thread B: CHECK (balance=100 >= 100? YES)
    Thread A: ACT (balance = 0)
    Thread B: ACT (balance = -100)  // OOPS! Overdraft!
*/
Balance :: struct {
    amount: int,
    mutex:  sync.Mutex,
}

g_balance: Balance

unsafe_withdraw :: proc(t: ^thread.Thread) {
    amount := t.user_index
    
    for _ in 0..<100 {
        // RACE: Check and act are not atomic!
        if g_balance.amount >= amount {
            // Another thread might withdraw between check and act!
            g_balance.amount -= amount
        }
    }
}

safe_withdraw :: proc(t: ^thread.Thread) {
    amount := t.user_index
    
    for _ in 0..<100 {
        sync.mutex_lock(&g_balance.mutex)
        if g_balance.amount >= amount {
            g_balance.amount -= amount
        }
        sync.mutex_unlock(&g_balance.mutex)
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 14: Race Condition Demo - Understanding Data Races")
    fmt.println("============================================================")
    fmt.println()
    
    expected_count := NUM_THREADS * ITERATIONS
    
    // ========================================================================
    // DEMO 1: Counter Race Condition
    // ========================================================================
    fmt.println("--- Demo 1: Counter Race Condition ---")
    fmt.println()
    fmt.printf("Running %d threads, each incrementing %d times\n",
               NUM_THREADS, ITERATIONS)
    fmt.printf("Expected result: %d\n", expected_count)
    fmt.println()
    
    // Run unsafe version multiple times to show inconsistency
    fmt.println("Unsafe (no synchronization) - Running 5 trials:")
    for trial in 0..<5 {
        g_unsafe.value = 0
        threads: [NUM_THREADS]^thread.Thread
        
        for i in 0..<NUM_THREADS {
            threads[i] = thread.create(unsafe_increment)
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        lost := expected_count - g_unsafe.value
        fmt.printf("  Trial %d: %d (lost %d increments)\n", 
                   trial + 1, g_unsafe.value, lost)
    }
    fmt.println()
    
    // Run safe version
    fmt.println("Safe (with mutex) - Running 5 trials:")
    for trial in 0..<5 {
        g_safe.value = 0
        threads: [NUM_THREADS]^thread.Thread
        
        for i in 0..<NUM_THREADS {
            threads[i] = thread.create(safe_increment)
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("  Trial %d: %d ✓\n", trial + 1, g_safe.value)
    }
    fmt.println()
    
    // ========================================================================
    // DEMO 2: Check-Then-Act Race Condition
    // ========================================================================
    fmt.println("--- Demo 2: Check-Then-Act Race Condition ---")
    fmt.println()
    
    fmt.println("Unsafe withdrawals (balance can go negative!):")
    for trial in 0..<3 {
        g_balance.amount = 1000  // Start with $1000
        threads: [4]^thread.Thread
        
        for i in 0..<4 {
            threads[i] = thread.create(unsafe_withdraw)
            threads[i].user_index = 10  // Each tries to withdraw $10
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("  Trial %d: Final balance = $%d\n", trial + 1, g_balance.amount)
    }
    fmt.println()
    
    fmt.println("Safe withdrawals (balance never negative):")
    for trial in 0..<3 {
        g_balance.amount = 1000
        threads: [4]^thread.Thread
        
        for i in 0..<4 {
            threads[i] = thread.create(safe_withdraw)
            threads[i].user_index = 10
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("  Trial %d: Final balance = $%d (>= 0) ✓\n", 
                   trial + 1, g_balance.amount)
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Why Race Conditions Are Dangerous ---")
    fmt.println()
    fmt.println("1. NON-DETERMINISTIC: Same code can produce different results")
    fmt.println("2. HARD TO REPRODUCE: May only fail under specific timing")
    fmt.println("3. SILENT CORRUPTION: No error message, just wrong data")
    fmt.println("4. PLATFORM-DEPENDENT: May work on one CPU, fail on another")
    fmt.println()
    
    fmt.println("--- Common Race Condition Patterns ---")
    fmt.println()
    fmt.println("1. Read-Modify-Write: counter += 1")
    fmt.println("2. Check-Then-Act: if (condition) { action }")
    fmt.println("3. Put-If-Absent: if (!exists) { create }")
    fmt.println()
    
    fmt.println("--- The Solution ---")
    fmt.println()
    fmt.println("Use synchronization primitives:")
    fmt.println("  - Mutex for exclusive access")
    fmt.println("  - RW_Mutex for reader/writer patterns")
    fmt.println("  - Atomic operations for simple values")
    fmt.println("  - Condition variables for waiting")
    fmt.println()
    
    fmt.println("============================================================")
    fmt.println("Example 14 completed!")
    fmt.println("============================================================")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 14: Race Condition Demo - Understanding Data Races
    ============================================================
    
    --- Demo 1: Counter Race Condition ---
    
    Running 8 threads, each incrementing 1000 times
    Expected result: 8000
    
    Unsafe (no synchronization) - Running 5 trials:
      Trial 1: 7234 (lost 766 increments)
      Trial 2: 7891 (lost 109 increments)
      Trial 3: 6543 (lost 1457 increments)
      Trial 4: 7012 (lost 988 increments)
      Trial 5: 7456 (lost 544 increments)
    
    Safe (with mutex) - Running 5 trials:
      Trial 1: 8000 ✓
      Trial 2: 8000 ✓
      Trial 3: 8000 ✓
      Trial 4: 8000 ✓
      Trial 5: 8000 ✓
    
    KEY TAKEAWAYS:
    ==============
    1. Race conditions cause unpredictable data corruption
    2. The same code can produce different results each run
    3. Simple operations like += are NOT atomic
    4. Always use synchronization when sharing mutable data
    5. Mutex eliminates race conditions by serializing access
*/
