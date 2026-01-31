/*
    Example 23: Wait Group - Waiting for Multiple Tasks
    ====================================================
    
    This example demonstrates Wait Groups, which allow you to wait
    for a collection of tasks to complete.
    
    KEY CONCEPTS:
    -------------
    1. sync.Wait_Group - Wait group type
    2. wait_group_add() - Add tasks to wait for
    3. wait_group_done() - Signal task completion
    4. wait_group_wait() - Wait for all tasks
    
    WAIT GROUP vs BARRIER:
    ----------------------
    Barrier: N threads all wait for each other
    Wait_Group: One thread waits for N tasks
    
    USE CASES:
    ----------
    - Waiting for multiple goroutine-like tasks
    - Fan-out/fan-in patterns
    - Parallel downloads/uploads
    - Batch processing
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// BASIC WAIT GROUP EXAMPLE
// ============================================================================
Basic_Worker_Data :: struct {
    wg:   ^sync.Wait_Group,
    id:   int,
    done: ^[5]bool,
}

basic_worker :: proc(t: ^thread.Thread) {
    data := cast(^Basic_Worker_Data)t.data
    
    fmt.printf("[Worker %d] Starting work...\n", data.id)
    time.sleep(time.Duration(30 * data.id) * time.Millisecond)
    fmt.printf("[Worker %d] Work complete!\n", data.id)
    
    sync.atomic_store(&data.done[data.id - 1], true)
    
    // Signal completion
    sync.wait_group_done(data.wg)
}

// ============================================================================
// DOWNLOAD SIMULATION
// ============================================================================
Download_Data :: struct {
    wg:       ^sync.Wait_Group,
    id:       int,
    url:      string,
    size:     int,
    mutex:    ^sync.Mutex,
    total:    ^int,
}

download_worker :: proc(t: ^thread.Thread) {
    data := cast(^Download_Data)t.data
    defer sync.wait_group_done(data.wg)  // Always signal done
    
    fmt.printf("[Download %d] Starting: %s\n", data.id, data.url)
    
    // Simulate download time proportional to size
    time.sleep(time.Duration(data.size / 10) * time.Millisecond)
    
    // Update total
    sync.mutex_lock(data.mutex)
    data.total^ += data.size
    sync.mutex_unlock(data.mutex)
    
    fmt.printf("[Download %d] Complete: %s (%d KB)\n",
               data.id, data.url, data.size)
}

// ============================================================================
// BATCH PROCESSING
// ============================================================================
Batch_Data :: struct {
    wg:         ^sync.Wait_Group,
    items:      []int,
    results:    []int,
    batch_id:   int,
}

batch_processor :: proc(t: ^thread.Thread) {
    data := cast(^Batch_Data)t.data
    defer sync.wait_group_done(data.wg)
    
    sum := 0
    for item in data.items {
        sum += item
    }
    data.results[data.batch_id] = sum
    
    fmt.printf("[Batch %d] Processed %d items, sum = %d\n",
               data.batch_id, len(data.items), sum)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 23: Wait Group - Waiting for Multiple Tasks")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Basic wait group
    // ========================================================================
    fmt.println("--- Test 1: Basic Wait Group ---")
    fmt.println()
    
    {
        wg: sync.Wait_Group
        done: [5]bool
        worker_data: [5]Basic_Worker_Data
        threads: [5]^thread.Thread
        
        // Add 5 tasks to the wait group
        sync.wait_group_add(&wg, 5)
        
        for i in 0..<5 {
            worker_data[i] = Basic_Worker_Data{
                wg   = &wg,
                id   = i + 1,
                done = &done,
            }
            threads[i] = thread.create(basic_worker)
            threads[i].data = &worker_data[i]
            thread.start(threads[i])
        }
        
        fmt.println("[Main] Waiting for all workers...")
        sync.wait_group_wait(&wg)
        fmt.println("[Main] All workers complete!")
        
        // Join threads (they're already done, this is cleanup)
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        all_done := true
        for d in done {
            if !d do all_done = false
        }
        
        if all_done {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Parallel downloads
    // ========================================================================
    fmt.println("--- Test 2: Parallel Downloads ---")
    fmt.println()
    
    {
        wg: sync.Wait_Group
        mutex: sync.Mutex
        total := 0
        
        urls := [?]string{
            "file1.zip",
            "file2.tar",
            "image.png",
            "data.json",
        }
        sizes := [?]int{500, 300, 200, 100}  // KB
        expected_total := 500 + 300 + 200 + 100
        
        download_data: [4]Download_Data
        threads: [4]^thread.Thread
        
        sync.wait_group_add(&wg, 4)
        
        for i in 0..<4 {
            download_data[i] = Download_Data{
                wg    = &wg,
                id    = i + 1,
                url   = urls[i],
                size  = sizes[i],
                mutex = &mutex,
                total = &total,
            }
            threads[i] = thread.create(download_worker)
            threads[i].data = &download_data[i]
            thread.start(threads[i])
        }
        
        fmt.println("[Main] Waiting for downloads...")
        sync.wait_group_wait(&wg)
        fmt.printf("[Main] All downloads complete! Total: %d KB\n", total)
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        if total == expected_total {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.printf("✗ Test 2 FAILED (expected %d, got %d)\n",
                       expected_total, total)
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Batch processing with results
    // ========================================================================
    fmt.println("--- Test 3: Batch Processing ---")
    fmt.println()
    
    {
        wg: sync.Wait_Group
        
        // Data to process in batches
        data := [?]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}
        expected_sum := 78  // 1+2+...+12
        
        BATCH_COUNT :: 3
        BATCH_SIZE :: 4
        
        results: [BATCH_COUNT]int
        batch_data: [BATCH_COUNT]Batch_Data
        threads: [BATCH_COUNT]^thread.Thread
        
        sync.wait_group_add(&wg, BATCH_COUNT)
        
        for i in 0..<BATCH_COUNT {
            start := i * BATCH_SIZE
            end := start + BATCH_SIZE
            
            batch_data[i] = Batch_Data{
                wg       = &wg,
                items    = data[start:end],
                results  = results[:],
                batch_id = i,
            }
            threads[i] = thread.create(batch_processor)
            threads[i].data = &batch_data[i]
            thread.start(threads[i])
        }
        
        sync.wait_group_wait(&wg)
        
        total_sum := 0
        for r in results {
            total_sum += r
        }
        
        fmt.printf("Batch results: %v\n", results)
        fmt.printf("Total sum: %d (expected: %d)\n", total_sum, expected_sum)
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        if total_sum == expected_sum {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // WAIT GROUP EXPLANATION
    // ========================================================================
    fmt.println("--- Wait Group Pattern ---")
    fmt.println()
    fmt.println("Setup:")
    fmt.println("  wg: sync.Wait_Group")
    fmt.println("  sync.wait_group_add(&wg, num_tasks)")
    fmt.println()
    fmt.println("In each task:")
    fmt.println("  defer sync.wait_group_done(&wg)  // Always signal!")
    fmt.println()
    fmt.println("Main thread:")
    fmt.println("  sync.wait_group_wait(&wg)  // Block until all done")
    fmt.println()
    fmt.println("Common mistakes:")
    fmt.println("  - Forgetting to call done()")
    fmt.println("  - Adding wrong count")
    fmt.println("  - Calling wait() before add()")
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
    fmt.println("Example 23 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Wait_Group for fan-out/fan-in patterns
    2. Add total count before starting tasks
    3. Each task MUST call done() (use defer!)
    4. Main thread calls wait() to block until complete
    5. Unlike barriers, only one thread needs to wait
    6. Useful for parallel processing of independent tasks
*/
