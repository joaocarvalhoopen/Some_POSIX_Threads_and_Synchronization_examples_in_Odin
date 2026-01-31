/*
    Example 34: Parallel For - Parallel For-Loop Pattern
    ======================================================
    
    This example implements a parallel for-loop pattern that
    distributes iterations across multiple worker threads.
    
    KEY CONCEPTS:
    -------------
    1. Chunking iterations into batches
    2. Using thread pool for iteration batches
    3. Handling uneven division of work
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// PARALLEL FOR IMPLEMENTATION
// ============================================================================
Parallel_For_Task :: struct {
    start_i:   int,
    end_i:     int,
    user_proc: proc(i: int, user_data: rawptr),
    user_data: rawptr,
}

parallel_for_worker :: proc(task: thread.Task) {
    data := cast(^Parallel_For_Task)task.data
    
    for i in data.start_i..<data.end_i {
        data.user_proc(i, data.user_data)
    }
}

// Parallel for-loop with configurable thread count
parallel_for :: proc(
    start, end: int,
    num_threads: int,
    user_proc: proc(i: int, user_data: rawptr),
    user_data: rawptr,
) {
    if start >= end do return
    
    total := end - start
    actual_threads := min(num_threads, total)
    
    tasks := make([]Parallel_For_Task, actual_threads)
    defer delete(tasks)
    
    // Divide work
    chunk_size := total / actual_threads
    remainder := total % actual_threads
    
    current := start
    for i in 0..<actual_threads {
        size := chunk_size
        if i < remainder do size += 1
        
        tasks[i] = Parallel_For_Task{
            start_i   = current,
            end_i     = current + size,
            user_proc = user_proc,
            user_data = user_data,
        }
        current += size
    }
    
    pool: thread.Pool
    thread.pool_init(&pool, context.allocator, actual_threads)
    defer thread.pool_destroy(&pool)
    
    for i in 0..<actual_threads {
        thread.pool_add_task(
            &pool,
            context.allocator,
            parallel_for_worker,
            &tasks[i],
        )
    }
    
    thread.pool_start(&pool)
    thread.pool_finish(&pool)
}

// ============================================================================
// EXAMPLE USAGE
// ============================================================================
Square_Data :: struct {
    input:  []int,
    output: []int,
    mutex:  sync.Mutex,
    count:  int,
}

square_each :: proc(i: int, user_data: rawptr) {
    data := cast(^Square_Data)user_data
    data.output[i] = data.input[i] * data.input[i]
    
    // Track completion
    sync.mutex_lock(&data.mutex)
    data.count += 1
    sync.mutex_unlock(&data.mutex)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 34: Parallel For - Parallel For-Loop Pattern")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Basic parallel for
    // ========================================================================
    fmt.println("--- Test 1: Basic Parallel For ---")
    fmt.println()
    
    {
        SIZE :: 20
        input: [SIZE]int
        output: [SIZE]int
        
        for i in 0..<SIZE {
            input[i] = i + 1
        }
        
        data := Square_Data{
            input  = input[:],
            output = output[:],
        }
        
        fmt.println("Squaring 20 numbers using 4 threads...")
        
        parallel_for(0, SIZE, 4, square_each, &data)
        
        // Verify
        all_correct := true
        for i in 0..<SIZE {
            expected := input[i] * input[i]
            if output[i] != expected {
                all_correct = false
                fmt.printf("Mismatch at %d: %d != %d\n", i, output[i], expected)
            }
        }
        
        fmt.println("Results (first 10):")
        for i in 0..<10 {
            fmt.printf("  %d^2 = %d\n", input[i], output[i])
        }
        fmt.println("  ...")
        
        if all_correct {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Uneven division
    // ========================================================================
    fmt.println("--- Test 2: Uneven Work Division ---")
    fmt.println()
    
    {
        // 17 items with 4 threads = uneven distribution
        SIZE :: 17
        input: [SIZE]int
        output: [SIZE]int
        
        for i in 0..<SIZE {
            input[i] = i * 2
        }
        
        data := Square_Data{
            input  = input[:],
            output = output[:],
        }
        
        fmt.println("Squaring 17 numbers using 4 threads (uneven division)...")
        fmt.println("Distribution: 5 + 4 + 4 + 4 = 17")
        
        parallel_for(0, SIZE, 4, square_each, &data)
        
        // Verify
        all_correct := true
        for i in 0..<SIZE {
            expected := input[i] * input[i]
            if output[i] != expected do all_correct = false
        }
        
        fmt.printf("Processed %d items\n", data.count)
        
        if all_correct && data.count == SIZE {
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
    fmt.println("--- Parallel For Pattern ---")
    fmt.println()
    fmt.println("Structure:")
    fmt.println("  parallel_for(start, end, num_threads, proc, data)")
    fmt.println()
    fmt.println("How it works:")
    fmt.println("  1. Divide [start, end) into num_threads chunks")
    fmt.println("  2. Create thread pool with num_threads workers")
    fmt.println("  3. Each worker processes its chunk sequentially")
    fmt.println("  4. Wait for all workers to complete")
    fmt.println()
    fmt.println("Work Distribution:")
    fmt.println("  - Chunks are as equal as possible")
    fmt.println("  - Remainder distributed to first chunks")
    fmt.println("  - Example: 17 items / 4 threads = 5+4+4+4")
    fmt.println()
    fmt.println("Thread Safety:")
    fmt.println("  - User proc must handle shared data safely")
    fmt.println("  - Use mutex or atomic operations if needed")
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
    fmt.println("Example 34 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Parallel for distributes loop iterations
    2. Chunk size = total / num_threads (with remainder)
    3. Each thread processes a contiguous range
    4. User provides iteration procedure
    5. Good for embarrassingly parallel loops
    6. User handles synchronization for shared data
*/
