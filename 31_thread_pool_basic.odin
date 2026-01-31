/*
    Example 31: Thread Pool Basic - Introduction to Thread Pools
    ==============================================================
    
    This example introduces Odin's built-in thread pool, which provides
    efficient task execution using a fixed set of worker threads.
    
    KEY CONCEPTS:
    -------------
    1. thread.Pool - Thread pool type
    2. pool_init() - Initialize with thread count
    3. pool_start() - Start worker threads
    4. pool_add_task() - Add tasks to the pool
    5. pool_finish() - Wait for all tasks and join
    6. pool_destroy() - Clean up resources
    
    WHY USE THREAD POOLS?
    ---------------------
    - Avoid thread creation overhead for each task
    - Control resource usage with fixed thread count
    - Automatic load balancing across threads
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"
import "core:mem"

// ============================================================================
// SIMPLE TASK
// ============================================================================
Task_Data :: struct {
    id:     int,
    input:  int,
    result: int,
}

simple_task :: proc(task: thread.Task) {
    data := cast(^Task_Data)task.data
    
    // Simulate work
    time.sleep(30 * time.Millisecond)
    
    // Compute result
    data.result = data.input * data.input
    
    fmt.printf("[Task %d] Computed %d^2 = %d\n", data.id, data.input, data.result)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 31: Thread Pool Basic")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Basic thread pool usage
    // ========================================================================
    fmt.println("--- Test 1: Basic Thread Pool Usage ---")
    fmt.println()
    
    {
        NUM_TASKS :: 8
        NUM_THREADS :: 4
        
        fmt.printf("Pool size: %d threads\n", NUM_THREADS)
        fmt.printf("Tasks to process: %d\n\n", NUM_TASKS)
        
        // Create task data
        task_data: [NUM_TASKS]Task_Data
        for i in 0..<NUM_TASKS {
            task_data[i] = Task_Data{
                id    = i + 1,
                input = i + 1,
            }
        }
        
        // Initialize pool
        pool: thread.Pool
        thread.pool_init(&pool, context.allocator, NUM_THREADS)
        defer thread.pool_destroy(&pool)
        
        // Add tasks
        for i in 0..<NUM_TASKS {
            thread.pool_add_task(
                &pool,
                context.allocator,
                simple_task,
                &task_data[i],
                i + 1,  // user_index
            )
        }
        
        // Start workers
        thread.pool_start(&pool)
        
        // Wait for completion
        thread.pool_finish(&pool)
        
        // Verify results
        all_correct := true
        for td in task_data {
            expected := td.input * td.input
            if td.result != expected {
                all_correct = false
            }
        }
        
        fmt.println()
        fmt.println("Results:")
        for td in task_data {
            fmt.printf("  Task %d: %d^2 = %d\n", td.id, td.input, td.result)
        }
        
        if all_correct {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Pool with more tasks than threads
    // ========================================================================
    fmt.println("--- Test 2: More Tasks Than Threads ---")
    fmt.println()
    
    {
        NUM_TASKS :: 12
        NUM_THREADS :: 3
        
        fmt.printf("Pool size: %d threads\n", NUM_THREADS)
        fmt.printf("Tasks: %d (4x more than threads)\n\n", NUM_TASKS)
        
        task_data: [NUM_TASKS]Task_Data
        for i in 0..<NUM_TASKS {
            task_data[i] = Task_Data{id = i + 1, input = (i + 1) * 10}
        }
        
        pool: thread.Pool
        thread.pool_init(&pool, context.allocator, NUM_THREADS)
        defer thread.pool_destroy(&pool)
        
        for i in 0..<NUM_TASKS {
            thread.pool_add_task(
                &pool,
                context.allocator,
                simple_task,
                &task_data[i],
            )
        }
        
        thread.pool_start(&pool)
        thread.pool_finish(&pool)
        
        // Verify
        all_correct := true
        for td in task_data {
            if td.result != td.input * td.input {
                all_correct = false
            }
        }
        
        fmt.println()
        fmt.println("Sample results:")
        for i in 0..<4 {
            td := task_data[i]
            fmt.printf("  Task %d: %d^2 = %d\n", td.id, td.input, td.result)
        }
        fmt.println("  ...")
        
        if all_correct {
            fmt.println("✓ Test 2 PASSED - All 12 tasks completed with 3 threads!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Thread Pool API ---")
    fmt.println()
    fmt.println("Initialization:")
    fmt.println("  pool: thread.Pool")
    fmt.println("  thread.pool_init(&pool, allocator, thread_count)")
    fmt.println()
    fmt.println("Adding Tasks:")
    fmt.println("  thread.pool_add_task(&pool, allocator, proc, data, user_index)")
    fmt.println()
    fmt.println("Running:")
    fmt.println("  thread.pool_start(&pool)   // Start worker threads")
    fmt.println("  thread.pool_finish(&pool)  // Wait for all tasks")
    fmt.println()
    fmt.println("Cleanup:")
    fmt.println("  thread.pool_destroy(&pool)")
    fmt.println()
    fmt.println("Task Procedure Signature:")
    fmt.println("  proc(task: thread.Task)")
    fmt.println("  Access data via: cast(^MyData)task.data")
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
    fmt.println("Example 31 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Thread pools reuse a fixed number of threads
    2. Tasks are queued and executed by available workers
    3. More efficient than creating new threads per task
    4. pool_finish() blocks until all tasks complete
    5. Always pool_destroy() when done
    6. Task data must remain valid until task completes
*/
