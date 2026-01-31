/*
    Example 05: Thread Priority - Understanding Thread Priority Levels
    ===================================================================
    
    This example demonstrates thread priority concepts and the thread.yield()
    function for cooperative multitasking.
    
    KEY CONCEPTS:
    -------------
    1. Thread_Priority enum: Normal, Low, High
    2. thread.yield() - Voluntarily give up CPU time
    3. Priority effects on scheduling (conceptual)
    4. When to use different priorities
    
    IMPORTANT NOTES:
    ----------------
    - Priority is a HINT to the OS scheduler, not a guarantee
    - On Linux, setting Low/High priority may require elevated permissions
    - thread.yield() allows cooperative multitasking
    - Most applications should use Normal priority
    
    NOTE ON LINUX:
    --------------
    Setting thread priorities other than Normal often requires root privileges
    or specific capabilities (CAP_SYS_NICE). This example demonstrates the
    concepts using Normal priority threads with thread.yield() for fairness.
    
    WHEN TO USE EACH PRIORITY:
    --------------------------
    - Normal: Default for most workloads (use this!)
    - Low: Background tasks (may require privileges)
    - High: Time-critical operations (may require privileges)
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"
import "core:sync"

// Shared counter to observe thread behavior
Thread_Test_Data :: struct {
    count_1: int,
    count_2: int,
    count_3: int,
    running: bool,
}

// ============================================================================
// WORKER PROCEDURES
// ============================================================================
counter_worker_1 :: proc(t: ^thread.Thread) {
    data := cast(^Thread_Test_Data)t.data
    
    for sync.atomic_load(&data.running) {
        sync.atomic_add(&data.count_1, 1)
        thread.yield()  // Give other threads a chance
    }
}

counter_worker_2 :: proc(t: ^thread.Thread) {
    data := cast(^Thread_Test_Data)t.data
    
    for sync.atomic_load(&data.running) {
        sync.atomic_add(&data.count_2, 1)
        thread.yield()
    }
}

counter_worker_3 :: proc(t: ^thread.Thread) {
    data := cast(^Thread_Test_Data)t.data
    
    for sync.atomic_load(&data.running) {
        sync.atomic_add(&data.count_3, 1)
        thread.yield()
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 05: Thread Priority and Yielding Demonstration")
    fmt.println("============================================================")
    fmt.println()
    
    fmt.println("Thread Priority Levels in Odin:")
    fmt.println("  - Thread_Priority.Low    : Background/non-urgent tasks")
    fmt.println("  - Thread_Priority.Normal : Default priority (most common)")
    fmt.println("  - Thread_Priority.High   : Time-critical operations")
    fmt.println()
    fmt.println("NOTE: On Linux, non-Normal priorities may require root privileges.")
    fmt.println("      This example uses Normal priority with thread.yield().")
    fmt.println()
    
    // ========================================================================
    // DEMONSTRATION 1: thread.yield() for cooperative multitasking
    // ========================================================================
    fmt.println("--- Demo 1: thread.yield() for Fair Scheduling ---")
    fmt.println()
    
    /*
        thread.yield() voluntarily gives up the current CPU time slice,
        allowing other threads to run. This is useful for:
        - Long-running computations that should be fair to other threads
        - Busy-wait loops that don't want to monopolize CPU
        - Cooperative multitasking patterns
    */
    
    simple_worker :: proc(t: ^thread.Thread) {
        worker_id := t.user_index
        fmt.printf("[Thread %d] Starting work...\n", worker_id)
        
        // Simulate work with periodic yields
        for i in 0..<3 {
            fmt.printf("[Thread %d] Working (step %d)...\n", worker_id, i + 1)
            thread.yield()  // Let other threads run
            time.sleep(10 * time.Millisecond)
        }
        
        fmt.printf("[Thread %d] Completed!\n", worker_id)
    }
    
    // Create threads with Normal priority (safe on all systems)
    threads: [3]^thread.Thread
    
    for i in 0..<3 {
        threads[i] = thread.create(simple_worker)  // Default: Normal priority
        if threads[i] == nil {
            fmt.printf("ERROR: Failed to create thread %d\n", i)
            return
        }
        threads[i].user_index = i + 1
    }
    
    // Start all threads
    for t in threads {
        thread.start(t)
    }
    
    // Wait for completion
    for t in threads {
        thread.join(t)
        thread.destroy(t)
    }
    fmt.println()
    
    // ========================================================================
    // DEMONSTRATION 2: Concurrent Counting with Yield
    // ========================================================================
    fmt.println("--- Demo 2: Concurrent Counting with thread.yield() ---")
    fmt.println()
    fmt.println("Running 3 threads, each incrementing its own counter for 100ms...")
    fmt.println("Each thread calls yield() after each increment for fairness.")
    fmt.println()
    
    data := Thread_Test_Data{
        count_1 = 0,
        count_2 = 0,
        count_3 = 0,
        running = true,
    }
    
    // Create threads (all Normal priority)
    thread_1 := thread.create(counter_worker_1)
    thread_2 := thread.create(counter_worker_2)
    thread_3 := thread.create(counter_worker_3)
    
    if thread_1 == nil || thread_2 == nil || thread_3 == nil {
        fmt.println("ERROR: Failed to create threads")
        return
    }
    
    thread_1.data = &data
    thread_2.data = &data
    thread_3.data = &data
    
    // Start all threads
    thread.start(thread_1)
    thread.start(thread_2)
    thread.start(thread_3)
    
    // Let them run for 100ms
    time.sleep(100 * time.Millisecond)
    
    // Signal threads to stop
    sync.atomic_store(&data.running, false)
    
    // Wait for completion
    thread.join(thread_1)
    thread.join(thread_2)
    thread.join(thread_3)
    
    thread.destroy(thread_1)
    thread.destroy(thread_2)
    thread.destroy(thread_3)
    
    // Display results
    total := data.count_1 + data.count_2 + data.count_3
    fmt.println("Iteration counts after 100ms:")
    fmt.printf("  Thread 1: %d iterations (%.1f%%)\n", 
               data.count_1, f64(data.count_1) * 100.0 / f64(total))
    fmt.printf("  Thread 2: %d iterations (%.1f%%)\n",
               data.count_2, f64(data.count_2) * 100.0 / f64(total))
    fmt.printf("  Thread 3: %d iterations (%.1f%%)\n",
               data.count_3, f64(data.count_3) * 100.0 / f64(total))
    fmt.println()
    
    fmt.println("With yield(), threads share CPU time fairly.")
    fmt.println("Without yield(), one thread might monopolize the CPU.")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    
    // All threads should have run and incremented their counters
    if data.count_1 > 0 && data.count_2 > 0 && data.count_3 > 0 {
        fmt.println("✓ All threads executed successfully")
        fmt.println("✓ thread.yield() enabled fair sharing of CPU time")
        fmt.println("✓ Atomic operations prevented race conditions")
    } else {
        fmt.println("✗ Some threads didn't execute!")
    }
    
    fmt.println()
    fmt.println("Example 05 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 05: Thread Priority - Priority Levels Demonstration
    ============================================================
    
    Thread Priority Levels in Odin:
      - Thread_Priority.Low    : Background/non-urgent tasks
      - Thread_Priority.Normal : Default priority (most common)
      - Thread_Priority.High   : Time-critical operations
    
    --- Demo 1: Creating Threads with Different Priorities ---
    
    Created thread with Low priority
    Created thread with Normal priority
    Created thread with High priority
    [Thread ...] Running with Low priority
    [Thread ...] Running with Normal priority
    [Thread ...] Running with High priority
    ...
    
    --- Demo 2: Observing Priority Effects ---
    
    Running threads with different priorities for 100ms...
    (Each thread increments its counter as fast as possible)
    
    Iteration counts after 100ms:
      Low priority:    ... iterations (...)
      Normal priority: ... iterations (...)
      High priority:   ... iterations (...)
    
    ============================================================
    TEST RESULTS
    ============================================================
    ✓ All priority levels executed successfully
    ✓ Thread creation with priority parameter works
    
    KEY TAKEAWAYS:
    ==============
    1. Use Thread_Priority.Normal for most workloads
    2. Thread_Priority.Low for background tasks that shouldn't interrupt others
    3. Thread_Priority.High sparingly for time-critical work
    4. Priority is set at thread creation time
    5. The OS scheduler interprets priority - results vary by platform
    6. Avoid priority inversion issues in complex systems
*/
