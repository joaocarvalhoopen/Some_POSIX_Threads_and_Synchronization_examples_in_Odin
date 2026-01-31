/*
    Example 32: Thread Pool Tasks - Managing Multiple Tasks
    =========================================================
    
    This example demonstrates adding and managing multiple
    different types of tasks in a thread pool.
    
    KEY CONCEPTS:
    -------------
    1. Different task types in same pool
    2. Task priorities via user_index
    3. Monitoring task progress
    4. pool_num_* status functions
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// DIFFERENT TASK TYPES
// ============================================================================
Compute_Task :: struct {
    id:     int,
    input:  int,
    output: int,
}

IO_Task :: struct {
    id:       int,
    filename: string,
    success:  bool,
}

Network_Task :: struct {
    id:       int,
    url:      string,
    status:   int,
}

// Task procedures
compute_proc :: proc(task: thread.Task) {
    data := cast(^Compute_Task)task.data
    
    // Simulate computation
    time.sleep(50 * time.Millisecond)
    data.output = data.input * data.input + data.input
    
    fmt.printf("[Compute %d] f(%d) = %d\n", data.id, data.input, data.output)
}

io_proc :: proc(task: thread.Task) {
    data := cast(^IO_Task)task.data
    
    // Simulate file I/O
    time.sleep(30 * time.Millisecond)
    data.success = true
    
    fmt.printf("[IO %d] Read '%s' - success\n", data.id, data.filename)
}

network_proc :: proc(task: thread.Task) {
    data := cast(^Network_Task)task.data
    
    // Simulate network request
    time.sleep(40 * time.Millisecond)
    data.status = 200
    
    fmt.printf("[Network %d] GET '%s' - status %d\n", data.id, data.url, data.status)
}

// ============================================================================
// STATUS MONITOR
// ============================================================================
Status_Data :: struct {
    pool:    ^thread.Pool,
    running: bool,
}

status_proc :: proc(t: ^thread.Thread) {
    data := cast(^Status_Data)t.data
    
    for data.running {
        waiting := thread.pool_num_waiting(data.pool)
        processing := thread.pool_num_in_processing(data.pool)
        done := thread.pool_num_done(data.pool)
        
        if waiting > 0 || processing > 0 {
            fmt.printf("  [Status] Waiting: %d, Processing: %d, Done: %d\n",
                       waiting, processing, done)
        }
        
        time.sleep(60 * time.Millisecond)
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 32: Thread Pool Tasks")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Mixed task types
    // ========================================================================
    fmt.println("--- Test 1: Mixed Task Types ---")
    fmt.println()
    
    {
        NUM_THREADS :: 3
        
        // Create task data
        compute_tasks: [3]Compute_Task
        io_tasks: [2]IO_Task
        network_tasks: [2]Network_Task
        
        for i in 0..<3 {
            compute_tasks[i] = Compute_Task{id = i + 1, input = (i + 1) * 5}
        }
        io_tasks[0] = IO_Task{id = 1, filename = "config.json"}
        io_tasks[1] = IO_Task{id = 2, filename = "data.csv"}
        network_tasks[0] = Network_Task{id = 1, url = "api.example.com/users"}
        network_tasks[1] = Network_Task{id = 2, url = "api.example.com/data"}
        
        pool: thread.Pool
        thread.pool_init(&pool, context.allocator, NUM_THREADS)
        defer thread.pool_destroy(&pool)
        
        // Add all tasks
        for i in 0..<3 {
            thread.pool_add_task(&pool, context.allocator, compute_proc, &compute_tasks[i])
        }
        for i in 0..<2 {
            thread.pool_add_task(&pool, context.allocator, io_proc, &io_tasks[i])
        }
        for i in 0..<2 {
            thread.pool_add_task(&pool, context.allocator, network_proc, &network_tasks[i])
        }
        
        fmt.printf("Added 7 tasks (3 compute, 2 IO, 2 network) to %d-thread pool\n\n", NUM_THREADS)
        
        thread.pool_start(&pool)
        thread.pool_finish(&pool)
        
        // Verify
        all_ok := true
        for ct in compute_tasks {
            if ct.output != ct.input * ct.input + ct.input do all_ok = false
        }
        for it in io_tasks {
            if !it.success do all_ok = false
        }
        for nt in network_tasks {
            if nt.status != 200 do all_ok = false
        }
        
        fmt.println()
        if all_ok {
            fmt.println("✓ Test 1 PASSED - All task types completed!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Status monitoring
    // ========================================================================
    fmt.println("--- Test 2: Pool Status Monitoring ---")
    fmt.println()
    
    {
        NUM_TASKS :: 10
        NUM_THREADS :: 2
        
        compute_tasks: [NUM_TASKS]Compute_Task
        for i in 0..<NUM_TASKS {
            compute_tasks[i] = Compute_Task{id = i + 1, input = i + 1}
        }
        
        pool: thread.Pool
        thread.pool_init(&pool, context.allocator, NUM_THREADS)
        defer thread.pool_destroy(&pool)
        
        // Add tasks
        for i in 0..<NUM_TASKS {
            thread.pool_add_task(&pool, context.allocator, compute_proc, &compute_tasks[i])
        }
        
        // Start status monitor
        status_data := Status_Data{pool = &pool, running = true}
        status_thread := thread.create(status_proc)
        status_thread.data = &status_data
        thread.start(status_thread)
        
        thread.pool_start(&pool)
        thread.pool_finish(&pool)
        
        // Stop monitor
        status_data.running = false
        thread.join(status_thread)
        thread.destroy(status_thread)
        
        // Verify
        all_ok := true
        for ct in compute_tasks {
            if ct.output != ct.input * ct.input + ct.input do all_ok = false
        }
        
        fmt.println()
        if all_ok {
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
    fmt.println("--- Pool Status Functions ---")
    fmt.println()
    fmt.println("pool_num_waiting(&pool)      // Tasks in queue")
    fmt.println("pool_num_in_processing(&pool) // Tasks currently running")
    fmt.println("pool_num_outstanding(&pool)  // waiting + processing")
    fmt.println("pool_num_done(&pool)         // Completed tasks")
    fmt.println("pool_is_empty(&pool)         // No tasks at all")
    fmt.println()
    fmt.println("These are informational and may not be perfectly")
    fmt.println("consistent due to concurrent updates.")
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
    fmt.println("Example 32 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Same pool can handle different task types
    2. Each task carries its own data pointer
    3. Status functions help monitor progress
    4. Pool balances work across worker threads
    5. Tasks execute in roughly FIFO order
    6. Use user_index for task identification
*/
