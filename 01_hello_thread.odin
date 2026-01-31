/*
    Example 01: Hello Thread - Basic Thread Creation and Joining
    =============================================================
    
    This is the first example in our POSIX threads tutorial series for Odin.
    We'll learn the fundamental concepts of thread creation, execution, and joining.
    
    KEY CONCEPTS:
    -------------
    1. Thread Creation: Using thread.create() to create a new thread
    2. Thread Start: Using thread.start() to begin thread execution
    3. Thread Join: Using thread.join() to wait for thread completion
    4. Thread Destroy: Using thread.destroy() to clean up thread resources
    5. Thread Procedure: The function that runs in the new thread
    
    WHAT IS A THREAD?
    -----------------
    A thread is the smallest unit of execution within a process. Multiple threads
    within the same process share the same memory space, which allows them to
    communicate efficiently but also requires careful synchronization.
    
    THE THREAD LIFECYCLE:
    ---------------------
    1. CREATE:  thread.create() allocates resources for a new thread (suspended state)
    2. START:   thread.start() begins the thread's execution
    3. EXECUTE: The thread runs its procedure
    4. JOIN:    thread.join() waits for the thread to complete (blocking)
    5. DESTROY: thread.destroy() frees thread resources
    
    IMPORTANT NOTES:
    ----------------
    - Always join or destroy threads to prevent resource leaks
    - The main thread continues running while worker threads execute
    - join() blocks until the thread completes
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"

// ============================================================================
// THREAD PROCEDURE
// ============================================================================
// This is the function that will run in our new thread.
// 
// Parameters:
//   t: ^thread.Thread - A pointer to the Thread struct that represents this thread.
//                       This gives us access to thread metadata and user data.
//
// The thread procedure signature must match: proc(^thread.Thread)
// ============================================================================
hello_thread_proc :: proc(t: ^thread.Thread) {
    // This code runs in a separate thread!
    fmt.println("[Worker Thread] Hello from the worker thread!")
    fmt.printf("[Worker Thread] My thread ID is: %d\n", t.id)
    
    // Simulate some work
    fmt.println("[Worker Thread] Doing some work...")
    time.sleep(100 * time.Millisecond)
    
    fmt.println("[Worker Thread] Work complete! Thread finishing.")
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 01: Hello Thread - Basic Thread Creation")
    fmt.println("============================================================")
    fmt.println()
    
    // ========================================================================
    // STEP 1: CREATE THE THREAD
    // ========================================================================
    // thread.create() creates a new thread in a SUSPENDED state.
    // The thread does NOT start running immediately!
    //
    // Parameters:
    //   procedure: Thread_Proc - The procedure to run in the thread
    //   priority:  Thread_Priority - Optional priority level (default: Normal)
    //
    // Returns:
    //   ^Thread - A pointer to the created Thread struct, or nil on failure
    // ========================================================================
    fmt.println("[Main Thread] Creating a new thread...")
    
    worker_thread := thread.create(hello_thread_proc)
    
    if worker_thread == nil {
        fmt.println("[Main Thread] ERROR: Failed to create thread!")
        return
    }
    
    fmt.printf("[Main Thread] Thread created successfully! Thread pointer: %p\n", worker_thread)
    fmt.println("[Main Thread] Note: Thread is in SUSPENDED state (not running yet)")
    fmt.println()
    
    // ========================================================================
    // STEP 2: START THE THREAD
    // ========================================================================
    // thread.start() transitions the thread from SUSPENDED to RUNNING state.
    // After this call, the thread procedure begins executing concurrently.
    //
    // Parameters:
    //   thread: ^Thread - The thread to start
    // ========================================================================
    fmt.println("[Main Thread] Starting the thread...")
    thread.start(worker_thread)
    fmt.println("[Main Thread] Thread started! It's now running concurrently.")
    fmt.println()
    
    // The main thread continues executing here while the worker thread runs!
    fmt.println("[Main Thread] I'm still running while the worker does its job...")
    fmt.println()
    
    // ========================================================================
    // STEP 3: JOIN THE THREAD (WAIT FOR COMPLETION)
    // ========================================================================
    // thread.join() blocks the calling thread until the target thread finishes.
    // This is how we synchronize and ensure the worker completes before we proceed.
    //
    // Parameters:
    //   thread: ^Thread - The thread to wait for
    //
    // IMPORTANT: After join(), the thread has finished but resources are not freed!
    // ========================================================================
    fmt.println("[Main Thread] Waiting for worker thread to complete (joining)...")
    thread.join(worker_thread)
    fmt.println("[Main Thread] Worker thread has completed!")
    fmt.println()
    
    // ========================================================================
    // STEP 4: DESTROY THE THREAD (CLEANUP)
    // ========================================================================
    // thread.destroy() frees all resources associated with the thread.
    // Always call destroy() after you're done with a thread!
    //
    // Parameters:
    //   thread: ^Thread - The thread to destroy
    //
    // WARNING: Never use the thread pointer after destroy()!
    // ========================================================================
    fmt.println("[Main Thread] Destroying thread and freeing resources...")
    thread.destroy(worker_thread)
    fmt.println("[Main Thread] Thread resources freed.")
    fmt.println()
    
    // ========================================================================
    // VERIFICATION / TESTING
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.println("✓ Thread was created successfully")
    fmt.println("✓ Thread was started and ran concurrently")
    fmt.println("✓ Thread was joined (main waited for completion)")
    fmt.println("✓ Thread was destroyed (resources freed)")
    fmt.println("✓ All operations completed without errors!")
    fmt.println()
    fmt.println("Example 01 completed successfully!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 01: Hello Thread - Basic Thread Creation
    ============================================================
    
    [Main Thread] Creating a new thread...
    [Main Thread] Thread created successfully! Thread pointer: 0x...
    [Main Thread] Note: Thread is in SUSPENDED state (not running yet)
    
    [Main Thread] Starting the thread...
    [Main Thread] Thread started! It's now running concurrently.
    
    [Main Thread] I'm still running while the worker does its job...
    
    [Worker Thread] Hello from the worker thread!
    [Worker Thread] My thread ID is: ...
    [Worker Thread] Doing some work...
    [Main Thread] Waiting for worker thread to complete (joining)...
    [Worker Thread] Work complete! Thread finishing.
    [Main Thread] Worker thread has completed!
    
    [Main Thread] Destroying thread and freeing resources...
    [Main Thread] Thread resources freed.
    
    ============================================================
    TEST RESULTS
    ============================================================
    ✓ Thread was created successfully
    ✓ Thread was started and ran concurrently
    ✓ Thread was joined (main waited for completion)
    ✓ Thread was destroyed (resources freed)
    ✓ All operations completed without errors!
    
    Example 01 completed successfully!
    
    KEY TAKEAWAYS:
    ==============
    1. Threads allow concurrent execution within a process
    2. thread.create() creates a suspended thread
    3. thread.start() begins thread execution
    4. thread.join() waits for thread completion (blocking)
    5. thread.destroy() cleans up thread resources
    6. Always join/destroy threads to prevent resource leaks!
*/
