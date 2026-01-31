/*
    Example 04: Thread Return Data - Returning Data from Threads
    =============================================================
    
    This example shows various patterns for getting results back from threads.
    
    KEY CONCEPTS:
    -------------
    1. Storing results in pre-allocated structures
    2. Using atomic operations for simple return values
    3. Aggregating results from multiple threads
    4. Thread-safe result collection
    
    RETURN PATTERNS:
    ----------------
    - Pre-allocated struct: Thread writes to a field in a provided struct
    - Shared result array: Each thread writes to its assigned index
    - Atomic accumulator: Multiple threads contribute to a single value atomically
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// Number of threads for testing
NUM_WORKERS :: 4

// ============================================================================
// PATTERN 1: Pre-allocated Result Struct
// ============================================================================
// Thread receives a pointer to a struct and fills in the result field
Computation_Result :: struct {
    input:       int,
    output:      int,
    success:     bool,
    error_msg:   string,
}

compute_square :: proc(t: ^thread.Thread) {
    result := cast(^Computation_Result)t.data
    
    // Simulate computation
    if result.input >= 0 {
        result.output = result.input * result.input
        result.success = true
        result.error_msg = ""
    } else {
        result.output = 0
        result.success = false
        result.error_msg = "Cannot square negative in this example"
    }
}

// ============================================================================
// PATTERN 2: Result Array with Thread Index
// ============================================================================
// Each thread writes to its own slot in a shared array
Results_Array :: struct {
    values:      [NUM_WORKERS]int,
    completed:   [NUM_WORKERS]bool,
}

array_worker :: proc(t: ^thread.Thread) {
    results := cast(^Results_Array)t.data
    my_index := t.user_index
    
    // Each thread computes something and stores in its slot
    // Formula: compute factorial of (index + 1)
    factorial := 1
    for i in 1..=(my_index + 1) {
        factorial *= i
    }
    
    // Write to our assigned slot - NO SYNCHRONIZATION NEEDED
    // because each thread writes to a different index
    results.values[my_index] = factorial
    results.completed[my_index] = true
}

// ============================================================================
// PATTERN 3: Atomic Accumulator
// ============================================================================
// Multiple threads contribute to a shared counter atomically
Atomic_Accumulator :: struct {
    total: int,
}

atomic_worker :: proc(t: ^thread.Thread) {
    acc := cast(^Atomic_Accumulator)t.data
    my_contribution := t.user_index + 1  // Thread 0 adds 1, thread 1 adds 2, etc.
    
    // Add our contribution atomically
    // This is thread-safe without explicit locks!
    sync.atomic_add(&acc.total, my_contribution)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 04: Thread Return Data - Getting Results from Threads")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Pre-allocated Result Struct
    // ========================================================================
    fmt.println("--- Test 1: Pre-allocated Result Struct ---")
    fmt.println()
    {
        // Prepare result structure
        result := Computation_Result{
            input   = 7,
            output  = 0,
            success = false,
        }
        
        // Create and run thread
        t := thread.create(compute_square)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        t.data = &result
        
        thread.start(t)
        thread.join(t)
        thread.destroy(t)
        
        // Check result
        expected := 49  // 7 * 7
        if result.success && result.output == expected {
            fmt.printf("Input: %d, Output: %d (expected: %d)\n",
                       result.input, result.output, expected)
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Result Array with Thread Index
    // ========================================================================
    fmt.println("--- Test 2: Result Array with Thread Index ---")
    fmt.println()
    {
        results: Results_Array
        threads: [NUM_WORKERS]^thread.Thread
        
        // Create and start all threads
        for i in 0..<NUM_WORKERS {
            threads[i] = thread.create(array_worker)
            if threads[i] == nil {
                fmt.println("ERROR: Failed to create thread")
                return
            }
            threads[i].data = &results
            threads[i].user_index = i
            thread.start(threads[i])
        }
        
        // Wait for all
        for i in 0..<NUM_WORKERS {
            thread.join(threads[i])
            thread.destroy(threads[i])
        }
        
        // Verify: factorial(1)=1, factorial(2)=2, factorial(3)=6, factorial(4)=24
        expected := [NUM_WORKERS]int{1, 2, 6, 24}
        all_correct := true
        
        fmt.println("Results from each thread:")
        for i in 0..<NUM_WORKERS {
            fmt.printf("  Thread %d: factorial(%d) = %d (expected: %d) %s\n",
                       i, i + 1, results.values[i], expected[i],
                       results.values[i] == expected[i] ? "✓" : "✗")
            if results.values[i] != expected[i] || !results.completed[i] {
                all_correct = false
            }
        }
        
        if all_correct {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Atomic Accumulator
    // ========================================================================
    fmt.println("--- Test 3: Atomic Accumulator ---")
    fmt.println()
    {
        acc := Atomic_Accumulator{total = 0}
        threads: [NUM_WORKERS]^thread.Thread
        
        // Create and start all threads
        for i in 0..<NUM_WORKERS {
            threads[i] = thread.create(atomic_worker)
            if threads[i] == nil {
                fmt.println("ERROR: Failed to create thread")
                return
            }
            threads[i].data = &acc
            threads[i].user_index = i
            thread.start(threads[i])
        }
        
        // Wait for all
        for i in 0..<NUM_WORKERS {
            thread.join(threads[i])
            thread.destroy(threads[i])
        }
        
        // Expected: 1 + 2 + 3 + 4 = 10
        expected := 10
        fmt.printf("Atomic total: %d (expected: %d)\n", acc.total, expected)
        
        if acc.total == expected {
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
    fmt.println("Example 04 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 04: Thread Return Data - Getting Results from Threads
    ============================================================
    
    --- Test 1: Pre-allocated Result Struct ---
    
    Input: 7, Output: 49 (expected: 49)
    ✓ Test 1 PASSED
    
    --- Test 2: Result Array with Thread Index ---
    
    Results from each thread:
      Thread 0: factorial(1) = 1 (expected: 1) ✓
      Thread 1: factorial(2) = 2 (expected: 2) ✓
      Thread 2: factorial(3) = 6 (expected: 6) ✓
      Thread 3: factorial(4) = 24 (expected: 24) ✓
    ✓ Test 2 PASSED
    
    --- Test 3: Atomic Accumulator ---
    
    Atomic total: 10 (expected: 10)
    ✓ Test 3 PASSED
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 3/3
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. Pre-allocated structs: Simple, clear ownership, good for single results
    2. Result arrays: Each thread writes to its own index - no sync needed
    3. Atomic operations: Safe concurrent writes to shared values
    4. Always join() threads before reading their results
    5. Design data structures to minimize sharing and contention
*/
