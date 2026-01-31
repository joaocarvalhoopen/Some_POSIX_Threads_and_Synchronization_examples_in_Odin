/*
    Example 33: Thread Pool Results - Collecting Results from Pool
    ================================================================
    
    This example shows how to collect and process results from
    completed pool tasks.
    
    KEY CONCEPTS:
    -------------
    1. pool_pop_done() - Get completed tasks
    2. Result aggregation patterns
    3. Using user_index for task tracking
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"

// ============================================================================
// TASK WITH RESULTS
// ============================================================================
Result_Task :: struct {
    task_id:   int,
    input:     int,
    result:    int,
    completed: bool,
}

result_proc :: proc(task: thread.Task) {
    data := cast(^Result_Task)task.data
    
    // Simulate computation
    time.sleep(20 * time.Millisecond)
    
    // Store result
    data.result = data.input * 2 + 1
    data.completed = true
    
    fmt.printf("[Task %d] 2*%d+1 = %d\n", data.task_id, data.input, data.result)
}

// ============================================================================
// PARALLEL MAP-REDUCE
// ============================================================================
Map_Task :: struct {
    id:           int,
    start_index:  int,
    end_index:    int,
    data:         []int,
    partial_sum:  int,
}

map_sum_proc :: proc(task: thread.Task) {
    data := cast(^Map_Task)task.data
    
    sum := 0
    for i in data.start_index..<data.end_index {
        sum += data.data[i]
    }
    data.partial_sum = sum
    
    fmt.printf("[Worker %d] Sum of [%d:%d] = %d\n",
               data.id, data.start_index, data.end_index, sum)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 33: Thread Pool Results")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Collecting individual task results
    // ========================================================================
    fmt.println("--- Test 1: Collecting Task Results ---")
    fmt.println()
    
    {
        NUM_TASKS :: 6
        
        tasks: [NUM_TASKS]Result_Task
        for i in 0..<NUM_TASKS {
            tasks[i] = Result_Task{
                task_id = i + 1,
                input   = (i + 1) * 10,
            }
        }
        
        pool: thread.Pool
        thread.pool_init(&pool, context.allocator, 3)
        defer thread.pool_destroy(&pool)
        
        // Add tasks with user_index for tracking
        for i in 0..<NUM_TASKS {
            thread.pool_add_task(
                &pool,
                context.allocator,
                result_proc,
                &tasks[i],
                i,  // user_index matches array index
            )
        }
        
        thread.pool_start(&pool)
        thread.pool_finish(&pool)
        
        // Process completed tasks using pool_pop_done
        completed_count := 0
        for {
            done_task, ok := thread.pool_pop_done(&pool)
            if !ok do break
            
            data := cast(^Result_Task)done_task.data
            fmt.printf("Collected result: Task %d -> %d\n", data.task_id, data.result)
            completed_count += 1
        }
        
        fmt.printf("\nCollected %d results\n", completed_count)
        
        // Verify all completed
        all_done := true
        for t in tasks {
            if !t.completed do all_done = false
        }
        
        if all_done && completed_count == NUM_TASKS {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Map-reduce pattern
    // ========================================================================
    fmt.println("--- Test 2: Map-Reduce Pattern ---")
    fmt.println()
    
    {
        // Create data
        SIZE :: 1000
        data: [SIZE]int
        for i in 0..<SIZE {
            data[i] = i + 1
        }
        expected_sum := SIZE * (SIZE + 1) / 2
        
        NUM_WORKERS :: 4
        chunk_size := SIZE / NUM_WORKERS
        
        map_tasks: [NUM_WORKERS]Map_Task
        for i in 0..<NUM_WORKERS {
            start := i * chunk_size
            end := start + chunk_size
            if i == NUM_WORKERS - 1 {
                end = SIZE  // Last worker gets remainder
            }
            
            map_tasks[i] = Map_Task{
                id          = i + 1,
                start_index = start,
                end_index   = end,
                data        = data[:],
            }
        }
        
        pool: thread.Pool
        thread.pool_init(&pool, context.allocator, NUM_WORKERS)
        defer thread.pool_destroy(&pool)
        
        // Map phase: add tasks
        for i in 0..<NUM_WORKERS {
            thread.pool_add_task(
                &pool,
                context.allocator,
                map_sum_proc,
                &map_tasks[i],
            )
        }
        
        thread.pool_start(&pool)
        thread.pool_finish(&pool)
        
        // Reduce phase: aggregate results
        total_sum := 0
        for mt in map_tasks {
            total_sum += mt.partial_sum
        }
        
        fmt.printf("\nReduce: %d + %d + %d + %d = %d\n",
                   map_tasks[0].partial_sum,
                   map_tasks[1].partial_sum,
                   map_tasks[2].partial_sum,
                   map_tasks[3].partial_sum,
                   total_sum)
        fmt.printf("Expected: %d\n", expected_sum)
        
        if total_sum == expected_sum {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Result Collection Patterns ---")
    fmt.println()
    fmt.println("Pattern 1: Direct Data Access")
    fmt.println("  - Store results in task data struct")
    fmt.println("  - Access after pool_finish()")
    fmt.println("  - Simple, works when data outlives pool")
    fmt.println()
    fmt.println("Pattern 2: pool_pop_done()")
    fmt.println("  - Call repeatedly until returns false")
    fmt.println("  - Provides the Task struct with data pointer")
    fmt.println("  - Useful for processing as tasks complete")
    fmt.println()
    fmt.println("Pattern 3: Map-Reduce")
    fmt.println("  - Map: divide work, each task produces partial result")
    fmt.println("  - Reduce: combine partial results after all complete")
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
    fmt.println("Example 33 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Results stored in task data structs
    2. pool_pop_done() retrieves completed tasks
    3. user_index helps track which task finished
    4. Map-reduce pattern for aggregating results
    5. Ensure task data remains valid until read
    6. pool_finish() waits for all tasks
*/
