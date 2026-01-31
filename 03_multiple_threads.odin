/*
    Example 03: Multiple Threads - Creating and Managing Multiple Threads
    ======================================================================
    
    This example demonstrates how to create, manage, and coordinate multiple
    threads working in parallel.
    
    KEY CONCEPTS:
    -------------
    1. Creating arrays of threads
    2. Starting multiple threads
    3. Using thread.join_multiple() for efficient waiting
    4. Distributing work across threads
    5. Thread identification and indexing
    
    PARALLELISM VS CONCURRENCY:
    ---------------------------
    - Concurrency: Multiple tasks making progress (may be interleaved)
    - Parallelism: Multiple tasks executing simultaneously (on multiple cores)
    
    This example shows TRUE parallelism - multiple threads run on different
    CPU cores at the same time.
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"
import "core:sync"

// Number of worker threads to create
NUM_THREADS :: 4

// ============================================================================
// SHARED DATA STRUCTURE
// ============================================================================
// Each thread gets its own work item, avoiding contention
Thread_Work :: struct {
    thread_id:  int,
    start_num:  int,
    end_num:    int,
    result:     int,
    completed:  bool,
}

// ============================================================================
// THREAD PROCEDURE
// ============================================================================
worker_thread :: proc(t: ^thread.Thread) {
    work := cast(^Thread_Work)t.data
    
    fmt.printf("[Thread %d] Starting work: sum from %d to %d\n",
               work.thread_id, work.start_num, work.end_num)
    
    // Compute partial sum
    sum := 0
    for i in work.start_num..=work.end_num {
        sum += i
    }
    
    // Simulate varying work times
    time.sleep(time.Duration(50 + work.thread_id * 10) * time.Millisecond)
    
    work.result = sum
    work.completed = true
    
    fmt.printf("[Thread %d] Completed! Partial sum = %d\n",
               work.thread_id, sum)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 03: Multiple Threads - Managing Multiple Threads")
    fmt.println("============================================================")
    fmt.println()
    
    // We'll compute sum of 1..1000 using 4 threads
    // Each thread computes a portion: 1-250, 251-500, 501-750, 751-1000
    TOTAL_RANGE :: 1000
    CHUNK_SIZE :: TOTAL_RANGE / NUM_THREADS
    
    fmt.printf("Computing sum of 1..%d using %d threads\n", TOTAL_RANGE, NUM_THREADS)
    fmt.printf("Each thread handles %d numbers\n", CHUNK_SIZE)
    fmt.println()
    
    // ========================================================================
    // ALLOCATE WORK ITEMS AND THREADS
    // ========================================================================
    work_items: [NUM_THREADS]Thread_Work
    threads: [NUM_THREADS]^thread.Thread
    
    // ========================================================================
    // CREATE AND CONFIGURE ALL THREADS
    // ========================================================================
    fmt.println("--- Creating and configuring threads ---")
    
    for i in 0..<NUM_THREADS {
        // Calculate work range for this thread
        work_items[i] = Thread_Work{
            thread_id = i,
            start_num = i * CHUNK_SIZE + 1,
            end_num   = (i + 1) * CHUNK_SIZE,
            result    = 0,
            completed = false,
        }
        
        // Create thread
        threads[i] = thread.create(worker_thread)
        if threads[i] == nil {
            fmt.printf("ERROR: Failed to create thread %d\n", i)
            return
        }
        
        // Assign work item to thread
        threads[i].data = &work_items[i]
        threads[i].user_index = i
        
        fmt.printf("Created thread %d: will compute sum(%d..%d)\n",
                   i, work_items[i].start_num, work_items[i].end_num)
    }
    fmt.println()
    
    // ========================================================================
    // START ALL THREADS
    // ========================================================================
    fmt.println("--- Starting all threads ---")
    start_time := time.now()
    
    for i in 0..<NUM_THREADS {
        thread.start(threads[i])
    }
    fmt.printf("All %d threads started!\n", NUM_THREADS)
    fmt.println()
    
    // ========================================================================
    // WAIT FOR ALL THREADS (METHOD 1: join_multiple)
    // ========================================================================
    fmt.println("--- Waiting for all threads to complete ---")
    
    // Convert fixed array to slice for join_multiple
    thread_slice := threads[:]
    
    // join_multiple waits for ALL threads efficiently
    // This is more efficient than joining one by one
    thread.join_multiple(..thread_slice)
    
    end_time := time.now()
    elapsed := time.diff(start_time, end_time)
    
    fmt.println("All threads completed!")
    fmt.printf("Total elapsed time: %v\n", elapsed)
    fmt.println()
    
    // ========================================================================
    // COLLECT RESULTS
    // ========================================================================
    fmt.println("--- Collecting results ---")
    
    total_sum := 0
    for i in 0..<NUM_THREADS {
        fmt.printf("Thread %d: sum(%d..%d) = %d\n",
                   i, work_items[i].start_num, work_items[i].end_num,
                   work_items[i].result)
        total_sum += work_items[i].result
    }
    fmt.println()
    
    // ========================================================================
    // CLEANUP
    // ========================================================================
    for i in 0..<NUM_THREADS {
        thread.destroy(threads[i])
    }
    
    // ========================================================================
    // VERIFY RESULTS
    // ========================================================================
    // Formula: sum(1..n) = n*(n+1)/2
    expected_sum := TOTAL_RANGE * (TOTAL_RANGE + 1) / 2
    
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.printf("Computed sum: %d\n", total_sum)
    fmt.printf("Expected sum: %d\n", expected_sum)
    
    // Verify all threads completed
    all_completed := true
    for i in 0..<NUM_THREADS {
        if !work_items[i].completed {
            all_completed = false
            break
        }
    }
    
    if total_sum == expected_sum && all_completed {
        fmt.println("✓ All tests PASSED!")
        fmt.println("  - All threads completed successfully")
        fmt.println("  - Sum computed correctly in parallel")
    } else {
        fmt.println("✗ Test FAILED!")
        if total_sum != expected_sum {
            fmt.println("  - Sum mismatch!")
        }
        if !all_completed {
            fmt.println("  - Some threads did not complete!")
        }
    }
    fmt.println()
    fmt.println("Example 03 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 03: Multiple Threads - Managing Multiple Threads
    ============================================================
    
    Computing sum of 1..1000 using 4 threads
    Each thread handles 250 numbers
    
    --- Creating and configuring threads ---
    Created thread 0: will compute sum(1..250)
    Created thread 1: will compute sum(251..500)
    Created thread 2: will compute sum(501..750)
    Created thread 3: will compute sum(751..1000)
    
    --- Starting all threads ---
    All 4 threads started!
    
    --- Waiting for all threads to complete ---
    [Thread 0] Starting work: sum from 1 to 250
    [Thread 1] Starting work: sum from 251 to 500
    [Thread 2] Starting work: sum from 501 to 750
    [Thread 3] Starting work: sum from 751 to 1000
    [Thread 0] Completed! Partial sum = 31375
    [Thread 1] Completed! Partial sum = 93875
    [Thread 2] Completed! Partial sum = 156375
    [Thread 3] Completed! Partial sum = 218875
    All threads completed!
    
    --- Collecting results ---
    Thread 0: sum(1..250) = 31375
    Thread 1: sum(251..500) = 93875
    Thread 2: sum(501..750) = 156375
    Thread 3: sum(751..1000) = 218875
    
    ============================================================
    TEST RESULTS
    ============================================================
    Computed sum: 500500
    Expected sum: 500500
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. Create an array of threads for managing multiple workers
    2. Each thread should have its own work item (avoid sharing data)
    3. Use thread.join_multiple() to efficiently wait for all threads
    4. Partition work evenly across threads for load balancing
    5. Always destroy all threads to free resources
*/
