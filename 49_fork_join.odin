/*
============================================================================
Example 49: Fork-Join Pattern
============================================================================
Fork-Join is a parallel programming pattern where a task is split into
subtasks (fork), which are processed in parallel, then results are
combined (join).

THE PATTERN:
1. Fork: Split work into independent subtasks
2. Execute: Run subtasks in parallel
3. Join: Wait for all subtasks and combine results

This is the foundation for divide-and-conquer parallelism.

EXAMPLES:
- Parallel merge sort
- Parallel quicksort
- Parallel tree traversal
- Parallel reduce operations

API COVERED:
- thread.Thread - Spawning parallel work
- sync.Wait_Group - Synchronizing fork/join
- Result aggregation patterns
- Recursive parallelism
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

// ============================================================================
// FORK-JOIN FRAMEWORK
// ============================================================================

// Threshold below which we don't fork (sequential execution)
FORK_THRESHOLD :: 1000

// Task result type
Fork_Result :: struct {
    value: int,
    mutex: sync.Mutex,
}

// Parallel sum using fork-join
Parallel_Sum_Task :: struct {
    data: []int,
    result: ^int,
    wg: ^sync.Wait_Group,
    depth: int,
}

parallel_sum_task :: proc(t: ^thread.Thread) {
    task := cast(^Parallel_Sum_Task)t.data
    defer sync.wait_group_done(task.wg)
    
    // Base case: small enough to compute sequentially
    if len(task.data) <= FORK_THRESHOLD || task.depth >= 4 {
        sum := 0
        for v in task.data {
            sum += v
        }
        sync.atomic_add(task.result, sum)
        return
    }
    
    // Fork: split into two halves
    mid := len(task.data) / 2
    left := task.data[:mid]
    right := task.data[mid:]
    
    // Create child wait group
    child_wg: sync.Wait_Group
    sync.wait_group_add(&child_wg, 2)
    
    left_task := Parallel_Sum_Task{
        data = left,
        result = task.result,
        wg = &child_wg,
        depth = task.depth + 1,
    }
    
    right_task := Parallel_Sum_Task{
        data = right,
        result = task.result,
        wg = &child_wg,
        depth = task.depth + 1,
    }
    
    // Fork left subtask to new thread
    left_thread := thread.create(parallel_sum_task)
    left_thread.data = &left_task
    thread.start(left_thread)
    
    // Execute right subtask in current thread (optimization)
    right_thread := thread.create(parallel_sum_task)
    right_thread.data = &right_task
    thread.start(right_thread)
    
    // Join: wait for both subtasks
    sync.wait_group_wait(&child_wg)
    
    thread.join(left_thread)
    thread.join(right_thread)
    thread.destroy(left_thread)
    thread.destroy(right_thread)
}

// Wrapper function
fork_join_sum :: proc(data: []int) -> int {
    if len(data) == 0 {
        return 0
    }
    
    result := 0
    wg: sync.Wait_Group
    sync.wait_group_add(&wg, 1)
    
    task := Parallel_Sum_Task{
        data = data,
        result = &result,
        wg = &wg,
        depth = 0,
    }
    
    task_thread := thread.create(parallel_sum_task)
    task_thread.data = &task
    thread.start(task_thread)
    
    sync.wait_group_wait(&wg)
    thread.join(task_thread)
    thread.destroy(task_thread)
    
    return result
}

// ============================================================================
// PARALLEL MAX USING FORK-JOIN
// ============================================================================

Max_Task :: struct {
    data: []int,
    result: ^int,
    wg: ^sync.Wait_Group,
    result_mutex: ^sync.Mutex,
    depth: int,
}

parallel_max_task :: proc(t: ^thread.Thread) {
    task := cast(^Max_Task)t.data
    defer sync.wait_group_done(task.wg)
    
    if len(task.data) == 0 {
        return
    }
    
    // Base case
    if len(task.data) <= FORK_THRESHOLD || task.depth >= 4 {
        local_max := task.data[0]
        for v in task.data[1:] {
            if v > local_max {
                local_max = v
            }
        }
        
        sync.mutex_lock(task.result_mutex)
        if local_max > task.result^ {
            task.result^ = local_max
        }
        sync.mutex_unlock(task.result_mutex)
        return
    }
    
    // Fork
    mid := len(task.data) / 2
    
    child_wg: sync.Wait_Group
    sync.wait_group_add(&child_wg, 2)
    
    left_task := Max_Task{
        data = task.data[:mid],
        result = task.result,
        wg = &child_wg,
        result_mutex = task.result_mutex,
        depth = task.depth + 1,
    }
    
    right_task := Max_Task{
        data = task.data[mid:],
        result = task.result,
        wg = &child_wg,
        result_mutex = task.result_mutex,
        depth = task.depth + 1,
    }
    
    left_t := thread.create(parallel_max_task)
    left_t.data = &left_task
    
    right_t := thread.create(parallel_max_task)
    right_t.data = &right_task
    
    thread.start(left_t)
    thread.start(right_t)
    
    sync.wait_group_wait(&child_wg)
    
    thread.join(left_t)
    thread.join(right_t)
    thread.destroy(left_t)
    thread.destroy(right_t)
}

fork_join_max :: proc(data: []int) -> int {
    if len(data) == 0 {
        return 0
    }
    
    result := data[0]  // Initialize with first element
    result_mutex: sync.Mutex
    wg: sync.Wait_Group
    sync.wait_group_add(&wg, 1)
    
    task := Max_Task{
        data = data,
        result = &result,
        wg = &wg,
        result_mutex = &result_mutex,
        depth = 0,
    }
    
    task_t := thread.create(parallel_max_task)
    task_t.data = &task
    thread.start(task_t)
    
    sync.wait_group_wait(&wg)
    thread.join(task_t)
    thread.destroy(task_t)
    
    return result
}

// ============================================================================
// MAIN - Test fork-join
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 49: Fork-Join Pattern")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Parallel Sum ---")
    fmt.println()
    
    {
        // Create test data
        SIZE :: 10000
        data: [SIZE]int
        expected := 0
        for i in 0..<SIZE {
            data[i] = i + 1
            expected += i + 1
        }
        
        fmt.printf("Summing %d elements...\n", SIZE)
        
        start := time.now()
        result := fork_join_sum(data[:])
        elapsed := time.duration_microseconds(time.since(start))
        
        fmt.printf("Result: %d (expected: %d)\n", result, expected)
        fmt.printf("Time: %d µs\n", elapsed)
        
        if result == expected {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 2: Parallel Max ---")
    fmt.println()
    
    {
        SIZE :: 5000
        data: [SIZE]int
        expected := 0
        
        // Create data with known max
        for i in 0..<SIZE {
            data[i] = (i * 7) % 1000
            if data[i] > expected {
                expected = data[i]
            }
        }
        
        fmt.printf("Finding max in %d elements...\n", SIZE)
        
        start := time.now()
        result := fork_join_max(data[:])
        elapsed := time.duration_microseconds(time.since(start))
        
        fmt.printf("Result: %d (expected: %d)\n", result, expected)
        fmt.printf("Time: %d µs\n", elapsed)
        
        if result == expected {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 3: Small Array (No Fork) ---")
    fmt.println()
    
    {
        data := [?]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10}
        expected := 55
        
        result := fork_join_sum(data[:])
        fmt.printf("Sum of [1..10]: %d (expected: %d)\n", result, expected)
        
        if result == expected {
            fmt.println("✓ Test 3 PASSED - Sequential fallback works!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 4: Empty Array ---")
    fmt.println()
    
    {
        empty: [0]int
        result := fork_join_sum(empty[:])
        fmt.printf("Sum of empty array: %d (expected: 0)\n", result)
        
        if result == 0 {
            fmt.println("✓ Test 4 PASSED - Edge case handled!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 4 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Fork-Join Pattern ---")
    fmt.println()
    fmt.println("Structure:")
    fmt.println("  if (task is small):")
    fmt.println("      solve sequentially")
    fmt.println("  else:")
    fmt.println("      fork(left half)")
    fmt.println("      fork(right half)")
    fmt.println("      join all")
    fmt.println("      combine results")
    fmt.println()
    fmt.println("Key concepts:")
    fmt.println("  - FORK_THRESHOLD: Don't fork for small tasks")
    fmt.println("  - Depth limit: Prevent excessive thread creation")
    fmt.println("  - Wait groups: Track completion of subtasks")
    fmt.println()
    fmt.println("Optimizations:")
    fmt.println("  - Execute one subtask in current thread")
    fmt.println("  - Use thread pool instead of creating threads")
    fmt.println("  - Work stealing for load balancing")
    fmt.println()
    fmt.println("Common applications:")
    fmt.println("  - Parallel sort (merge sort, quicksort)")
    fmt.println("  - Parallel reduce (sum, max, min)")
    fmt.println("  - Tree/graph traversal")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.printf("Tests passed: %d/4\n", tests_passed)
    if tests_passed == 4 {
        fmt.println("✓ All tests PASSED!")
    } else {
        fmt.println("✗ Some tests FAILED!")
    }
    fmt.println()
    fmt.println("Example 49 completed!")
}
