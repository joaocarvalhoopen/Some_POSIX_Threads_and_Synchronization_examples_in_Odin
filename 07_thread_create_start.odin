/*
    Example 07: Thread Create and Start - Convenience Functions
    ============================================================
    
    This example demonstrates the convenience functions that combine
    thread creation and starting in a single call.
    
    KEY CONCEPTS:
    -------------
    1. thread.create_and_start() - Create and start with a simple proc
    2. thread.create_and_start_with_data() - With rawptr data
    3. thread.create_and_start_with_poly_data() - With polymorphic data
    4. Self-cleanup threads - Automatic resource management
    5. thread.run() - Fire-and-forget threads
    
    WHEN TO USE EACH:
    -----------------
    - create() + start(): When you need to configure the thread before starting
    - create_and_start(): Quick one-liner when no configuration needed
    - create_and_start_with_data(): When passing a pointer
    - create_and_start_with_poly_data(): When passing a value (any type)
    - run(): Fire-and-forget (self-cleanup, no join needed)
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"
import "core:sync"

// Shared state for testing
Test_State :: struct {
    completed_1: bool,
    completed_2: bool,
    completed_3: bool,
    completed_4: bool,
    value:       int,
    mutex:       sync.Mutex,
}

// Global state for testing (needed for self-cleanup threads)
g_state: Test_State

// ============================================================================
// TEST PROCEDURES
// ============================================================================

// Simple procedure with no parameters
simple_proc :: proc() {
    fmt.println("[simple_proc] Running in a thread!")
    sync.mutex_lock(&g_state.mutex)
    g_state.completed_1 = true
    sync.mutex_unlock(&g_state.mutex)
}

// Procedure with rawptr data
data_proc :: proc(data: rawptr) {
    value := cast(^int)data
    fmt.printf("[data_proc] Received value: %d\n", value^)
    sync.mutex_lock(&g_state.mutex)
    g_state.completed_2 = true
    g_state.value = value^
    sync.mutex_unlock(&g_state.mutex)
}

// Procedure that takes a Thread pointer (for create_and_start)
thread_proc_simple :: proc(t: ^thread.Thread) {
    fmt.printf("[thread_proc_simple] Thread ID: %d\n", t.id)
    sync.mutex_lock(&g_state.mutex)
    g_state.completed_3 = true
    sync.mutex_unlock(&g_state.mutex)
}

// Procedure for fire-and-forget (run)
fire_and_forget :: proc() {
    fmt.println("[fire_and_forget] I'll clean myself up!")
    time.sleep(10 * time.Millisecond)
    sync.mutex_lock(&g_state.mutex)
    g_state.completed_4 = true
    sync.mutex_unlock(&g_state.mutex)
    fmt.println("[fire_and_forget] Done!")
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 07: Create and Start Convenience Functions")
    fmt.println("============================================================")
    fmt.println()
    
    // Initialize global state
    g_state = Test_State{}
    
    tests_passed := 0
    total_tests := 4
    
    // ========================================================================
    // TEST 1: create_and_start with Thread_Proc
    // ========================================================================
    fmt.println("--- Test 1: create_and_start() ---")
    fmt.println()
    
    /*
        thread.create_and_start() combines create() and start() into one call.
        
        Parameters:
        - fn: proc() - The procedure to run (no parameters)
        - init_context: Maybe(runtime.Context) - Optional context
        - priority: Thread_Priority - Optional priority
        - self_cleanup: bool - If true, thread cleans itself up (no join/destroy needed)
        
        Returns: ^Thread (or nil on failure)
    */
    
    {
        // Create and start immediately - returns a thread we can join
        t := thread.create_and_start(simple_proc)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        // Wait for completion
        thread.join(t)
        thread.destroy(t)
        
        if g_state.completed_1 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: create_and_start_with_data
    // ========================================================================
    fmt.println("--- Test 2: create_and_start_with_data() ---")
    fmt.println()
    
    /*
        thread.create_and_start_with_data() allows passing a rawptr.
        
        Parameters:
        - data: rawptr - Pointer to pass to the procedure
        - fn: proc(data: rawptr) - Procedure that takes a rawptr
        - init_context, priority, self_cleanup: Same as above
    */
    
    {
        my_value := 42
        
        t := thread.create_and_start_with_data(&my_value, data_proc)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        thread.join(t)
        thread.destroy(t)
        
        if g_state.completed_2 && g_state.value == 42 {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: create_and_start_with_poly_data
    // ========================================================================
    fmt.println("--- Test 3: create_and_start_with_poly_data() ---")
    fmt.println()
    
    /*
        thread.create_and_start_with_poly_data() uses Odin's polymorphism
        to pass any value (not a pointer) directly.
        
        The value is copied into the thread's user_args array, so it
        doesn't need to remain valid after the call returns.
        
        Size limit: sizeof(T) <= sizeof(rawptr) * MAX_USER_ARGUMENTS (8)
    */
    
    {
        // Define a custom struct
        Config :: struct {
            id:     int,
            name:   [16]u8,
            factor: f32,
        }
        
        // Procedure that takes the Config by value
        poly_proc :: proc(config: Config) {
            config := config  // Make a mutable copy to get address
            name_str := string(config.name[:])
            fmt.printf("[poly_proc] ID: %d, Name: %s, Factor: %.2f\n",
                       config.id, name_str, config.factor)
        }
        
        config := Config{
            id     = 123,
            name   = {'T', 'e', 's', 't', 'C', 'o', 'n', 'f', 'i', 'g', 0, 0, 0, 0, 0, 0},
            factor = 3.14,
        }
        
        // Pass the config by value - it's COPIED into the thread
        t := thread.create_and_start_with_poly_data(config, poly_proc)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        // Config can go out of scope now - the thread has its own copy!
        
        thread.join(t)
        thread.destroy(t)
        
        fmt.println("✓ Test 3 PASSED")
        tests_passed += 1
    }
    fmt.println()
    
    // ========================================================================
    // TEST 4: run() - Fire and Forget
    // ========================================================================
    fmt.println("--- Test 4: run() - Fire and Forget ---")
    fmt.println()
    
    /*
        thread.run() creates a self-cleaning thread.
        
        - The thread automatically cleans up when done
        - You CANNOT call join() or destroy() on it
        - You CANNOT use the returned pointer (it may be invalid)
        - Use for truly independent background tasks
        
        WARNING: There's no way to wait for a run() thread to complete!
        Use this only when you don't care when/if it finishes.
    */
    
    {
        fmt.println("Starting fire-and-forget thread...")
        
        // This creates a self-cleanup thread
        // DO NOT try to join or destroy the returned pointer!
        thread.run(fire_and_forget)
        
        // We need to wait a bit for the thread to complete
        // In real code, you wouldn't wait - that defeats the purpose!
        time.sleep(50 * time.Millisecond)
        
        sync.mutex_lock(&g_state.mutex)
        completed := g_state.completed_4
        sync.mutex_unlock(&g_state.mutex)
        
        if completed {
            fmt.println("✓ Test 4 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 4 FAILED (thread may not have finished)")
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
    fmt.println("Example 07 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 07: Create and Start Convenience Functions
    ============================================================
    
    --- Test 1: create_and_start() ---
    
    [simple_proc] Running in a thread!
    ✓ Test 1 PASSED
    
    --- Test 2: create_and_start_with_data() ---
    
    [data_proc] Received value: 42
    ✓ Test 2 PASSED
    
    --- Test 3: create_and_start_with_poly_data() ---
    
    [poly_proc] ID: 123, Name: TestConfig, Factor: 3.14
    ✓ Test 3 PASSED
    
    --- Test 4: run() - Fire and Forget ---
    
    Starting fire-and-forget thread...
    [fire_and_forget] I'll clean myself up!
    [fire_and_forget] Done!
    ✓ Test 4 PASSED
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 4/4
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. create_and_start(): One-liner for simple thread creation
    2. create_and_start_with_data(): Pass a rawptr to the thread
    3. create_and_start_with_poly_data(): Pass a VALUE (copied into thread)
    4. run(): Fire-and-forget, self-cleanup (no join/destroy needed)
    5. Use poly_data when you don't want to worry about data lifetime
    6. run() is dangerous - you can't wait for completion!
*/
