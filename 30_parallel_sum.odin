/*
    Example 30: Parallel Sum - Parallel Array Summation
    =====================================================
    
    This example demonstrates dividing work across multiple threads
    to sum a large array in parallel.
    
    KEY CONCEPTS:
    -------------
    1. Work partitioning - dividing data into chunks
    2. Independent computation - no synchronization during sum
    3. Result aggregation - combining partial results
    4. Speedup analysis - comparing sequential vs parallel
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// PARALLEL SUM IMPLEMENTATION
// ============================================================================
Worker_Data :: struct {
    data:      []int,
    result:    int,
    worker_id: int,
}

sum_worker :: proc(t: ^thread.Thread) {
    data := cast(^Worker_Data)t.data
    
    // Sum our portion
    sum := 0
    for v in data.data {
        sum += v
    }
    data.result = sum
    
    // Debug output
    fmt.printf("[Worker %d] Summed %d elements, result = %d\n",
               data.worker_id, len(data.data), sum)
}

parallel_sum :: proc(data: []int, num_workers_param: int) -> int {
    if len(data) == 0 do return 0
    num_workers := num_workers_param
    if num_workers <= 0 do num_workers = 1
    
    // Create worker data
    workers := make([]Worker_Data, num_workers)
    defer delete(workers)
    
    threads := make([]^thread.Thread, num_workers)
    defer delete(threads)
    
    // Divide work
    chunk_size := len(data) / num_workers
    remainder := len(data) % num_workers
    
    offset := 0
    for i in 0..<num_workers {
        // Last worker gets extra if not evenly divisible
        size := chunk_size
        if i < remainder do size += 1
        
        workers[i] = Worker_Data{
            data      = data[offset:offset + size],
            worker_id = i + 1,
        }
        offset += size
        
        threads[i] = thread.create(sum_worker)
        threads[i].data = &workers[i]
        thread.start(threads[i])
    }
    
    // Wait and collect results
    total := 0
    for i in 0..<num_workers {
        thread.join(threads[i])
        total += workers[i].result
        thread.destroy(threads[i])
    }
    
    return total
}

sequential_sum :: proc(data: []int) -> int {
    sum := 0
    for v in data {
        sum += v
    }
    return sum
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 30: Parallel Sum - Parallel Array Summation")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Basic parallel sum
    // ========================================================================
    fmt.println("--- Test 1: Basic Parallel Sum ---")
    fmt.println()
    
    {
        data := [?]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10}
        expected := 55
        
        fmt.printf("Data: %v\n", data)
        fmt.println("Using 3 workers")
        fmt.println()
        
        result := parallel_sum(data[:], 3)
        
        fmt.printf("\nParallel sum: %d (expected: %d)\n", result, expected)
        
        if result == expected {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Larger array with more workers
    // ========================================================================
    fmt.println("--- Test 2: Large Array ---")
    fmt.println()
    
    {
        SIZE :: 1000
        data: [SIZE]int
        
        // Initialize: data[i] = i + 1, so sum = n*(n+1)/2
        for i in 0..<SIZE {
            data[i] = i + 1
        }
        expected := SIZE * (SIZE + 1) / 2
        
        fmt.printf("Array size: %d\n", SIZE)
        fmt.println("Using 4 workers")
        fmt.println()
        
        result := parallel_sum(data[:], 4)
        
        fmt.printf("Parallel sum: %d (expected: %d)\n", result, expected)
        
        if result == expected {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Correctness verification
    // ========================================================================
    fmt.println("--- Test 3: Verification Against Sequential ---")
    fmt.println()
    
    {
        SIZE :: 10000
        data: [SIZE]int
        
        // Mix of positive and negative
        for i in 0..<SIZE {
            data[i] = (i % 100) - 50
        }
        
        seq_result := sequential_sum(data[:])
        par_result := parallel_sum(data[:], 8)
        
        fmt.printf("Array size: %d\n", SIZE)
        fmt.printf("Sequential sum: %d\n", seq_result)
        fmt.printf("Parallel sum (8 workers): %d\n", par_result)
        
        if seq_result == par_result {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // PERFORMANCE COMPARISON
    // ========================================================================
    fmt.println("--- Performance Comparison ---")
    fmt.println()
    
    {
        SIZE :: 100000
        data := make([]int, SIZE)
        defer delete(data)
        
        for i in 0..<SIZE {
            data[i] = i + 1
        }
        
        // Sequential
        seq_start := time.now()
        seq_result := sequential_sum(data[:])
        seq_time := time.diff(seq_start, time.now())
        
        // Parallel with different worker counts
        worker_counts := [?]int{1, 2, 4, 8}
        for workers in worker_counts {
            par_start := time.now()
            _ = parallel_sum(data[:], workers)
            par_time := time.diff(par_start, time.now())
            
            fmt.printf("%d workers: %v\n", workers, par_time)
        }
        
        fmt.printf("Sequential: %v (result: %d)\n", seq_time, seq_result)
        
        fmt.println()
        fmt.println("Note: For small arrays, thread overhead may dominate.")
        fmt.println("Parallel speedup is more visible with larger datasets")
        fmt.println("and compute-intensive operations.")
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Parallel Sum Pattern ---")
    fmt.println()
    fmt.println("Work Division:")
    fmt.println("  1. Divide array into N chunks (one per worker)")
    fmt.println("  2. Each worker sums its chunk independently")
    fmt.println("  3. Main thread collects and sums partial results")
    fmt.println()
    fmt.println("Key Properties:")
    fmt.println("  - No synchronization during computation")
    fmt.println("  - Work is embarrassingly parallel")
    fmt.println("  - Linear speedup possible")
    fmt.println()
    fmt.println("When to Use:")
    fmt.println("  - Large datasets")
    fmt.println("  - Independent element processing")
    fmt.println("  - CPU-bound computation")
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
    fmt.println("Example 30 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Divide data into independent chunks
    2. Each thread processes its chunk
    3. Combine results after all complete
    4. No locks needed during parallel phase
    5. Thread overhead matters for small tasks
    6. Perfect for "embarrassingly parallel" problems
*/
