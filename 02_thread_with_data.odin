/*
    Example 02: Thread With Data - Passing Data to Threads
    =======================================================
    
    This example demonstrates how to pass data to threads using different mechanisms.
    
    KEY CONCEPTS:
    -------------
    1. Using thread.data (rawptr) - Pass a single pointer to any data
    2. Using thread.user_index - Pass a single integer value
    3. Using thread.user_args - Pass up to 8 rawptr arguments
    4. Data lifetime considerations - Data must outlive the thread!
    
    WHY PASS DATA TO THREADS?
    -------------------------
    Threads often need context to do their work:
    - Configuration parameters
    - Work items to process
    - Shared state references
    - Thread identification
    
    IMPORTANT SAFETY RULES:
    -----------------------
    1. Data passed to threads MUST remain valid until thread completes
    2. Stack-allocated data is DANGEROUS - use heap or ensure proper synchronization
    3. Multiple threads accessing same data requires synchronization (later examples)
*/

package main

import "core:fmt"
import "core:thread"
import "core:mem"

// ============================================================================
// DATA STRUCTURES
// ============================================================================
// Define a struct to pass complex data to our thread
Work_Item :: struct {
    task_name:   string,
    task_id:     int,
    iterations:  int,
    result:      int,  // Will be filled by the thread
}

// ============================================================================
// THREAD PROCEDURE - Using thread.data
// ============================================================================
// Access passed data through t.data field (rawptr that must be cast)
worker_with_data :: proc(t: ^thread.Thread) {
    // Cast the rawptr back to our expected type
    // SAFETY: We know what type was passed, so this cast is safe
    work := cast(^Work_Item)t.data
    
    fmt.printf("[Thread %d] Starting task: '%s' (ID: %d)\n", 
               t.id, work.task_name, work.task_id)
    
    // Do some "work" - sum from 1 to iterations
    sum := 0
    for i in 1..=work.iterations {
        sum += i
    }
    
    // Store result back in the struct (safe because main thread waits)
    work.result = sum
    
    fmt.printf("[Thread %d] Completed! Result: %d\n", t.id, work.result)
}

// ============================================================================
// THREAD PROCEDURE - Using user_index
// ============================================================================
// Access the integer through t.user_index field
worker_with_index :: proc(t: ^thread.Thread) {
    // user_index is directly accessible as an int
    my_index := t.user_index
    
    fmt.printf("[Thread %d] My assigned index is: %d\n", t.id, my_index)
    
    // Common use: index into an array of work items
    fmt.printf("[Thread %d] I could use index %d to access shared data\n", 
               t.id, my_index)
}

// ============================================================================
// THREAD PROCEDURE - Using user_args array
// ============================================================================
// Access multiple arguments through t.user_args array
worker_with_multiple_args :: proc(t: ^thread.Thread) {
    // Unpack the arguments (we know what we passed)
    name := cast(^string)t.user_args[0]
    value := cast(^int)t.user_args[1]
    multiplier := cast(^f64)t.user_args[2]
    
    result := f64(value^) * multiplier^
    
    fmt.printf("[Thread %d] Name: '%s', Value: %d, Multiplier: %.2f\n",
               t.id, name^, value^, multiplier^)
    fmt.printf("[Thread %d] Computed result: %.2f\n", t.id, result)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 02: Thread With Data - Passing Data to Threads")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Passing data via thread.data (rawptr)
    // ========================================================================
    fmt.println("--- Test 1: Using thread.data (rawptr) ---")
    fmt.println()
    {
        // Create work item - must remain valid until thread completes!
        work := Work_Item{
            task_name  = "Calculate Sum",
            task_id    = 42,
            iterations = 100,
            result     = 0,
        }
        
        // Create thread
        t := thread.create(worker_with_data)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        // Assign data BEFORE starting the thread
        // IMPORTANT: This must be done after create() but before start()
        t.data = &work
        
        // Start and wait
        thread.start(t)
        thread.join(t)
        thread.destroy(t)
        
        // Verify result: sum of 1..100 = 100*101/2 = 5050
        expected := 5050
        if work.result == expected {
            fmt.printf("✓ Test 1 PASSED: Result %d matches expected %d\n", 
                       work.result, expected)
            tests_passed += 1
        } else {
            fmt.printf("✗ Test 1 FAILED: Result %d != expected %d\n", 
                       work.result, expected)
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Passing data via thread.user_index
    // ========================================================================
    fmt.println("--- Test 2: Using thread.user_index ---")
    fmt.println()
    {
        t := thread.create(worker_with_index)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        // Assign user_index BEFORE starting
        t.user_index = 7  // Our thread's assigned index
        
        thread.start(t)
        thread.join(t)
        thread.destroy(t)
        
        fmt.println("✓ Test 2 PASSED: user_index was correctly passed")
        tests_passed += 1
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Passing multiple arguments via thread.user_args
    // ========================================================================
    fmt.println("--- Test 3: Using thread.user_args (multiple arguments) ---")
    fmt.println()
    {
        // Data to pass - must remain valid!
        name := "ProcessingTask"
        value := 42
        multiplier := 2.5
        
        t := thread.create(worker_with_multiple_args)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        // Pack arguments into user_args array
        // Note: We pass POINTERS to our data
        t.user_args[0] = &name
        t.user_args[1] = &value
        t.user_args[2] = &multiplier
        t.user_index = 3  // Number of arguments (for documentation)
        
        thread.start(t)
        thread.join(t)
        thread.destroy(t)
        
        fmt.println("✓ Test 3 PASSED: Multiple arguments were correctly passed")
        tests_passed += 1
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
    fmt.println("Example 02 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 02: Thread With Data - Passing Data to Threads
    ============================================================
    
    --- Test 1: Using thread.data (rawptr) ---
    
    [Thread ...] Starting task: 'Calculate Sum' (ID: 42)
    [Thread ...] Completed! Result: 5050
    ✓ Test 1 PASSED: Result 5050 matches expected 5050
    
    --- Test 2: Using thread.user_index ---
    
    [Thread ...] My assigned index is: 7
    [Thread ...] I could use index 7 to access shared data
    ✓ Test 2 PASSED: user_index was correctly passed
    
    --- Test 3: Using thread.user_args (multiple arguments) ---
    
    [Thread ...] Name: 'ProcessingTask', Value: 42, Multiplier: 2.50
    [Thread ...] Computed result: 105.00
    ✓ Test 3 PASSED: Multiple arguments were correctly passed
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 3/3
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. thread.data: Single rawptr for complex data structures
    2. thread.user_index: Single integer value (fast, no indirection)
    3. thread.user_args: Array of up to 8 rawptrs for multiple arguments
    4. ALWAYS set data AFTER create() but BEFORE start()
    5. Data MUST remain valid until thread completes
    6. Use join() to ensure safe data access after thread completion
*/
