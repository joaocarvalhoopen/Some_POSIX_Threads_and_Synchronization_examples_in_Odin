/*
============================================================================
Example 45: Countdown Latch
============================================================================
A countdown latch is a synchronization primitive that allows one or more
threads to wait until a set of operations in other threads completes.

THE PATTERN:
- Initialize with a count N
- Threads call count_down() to decrement
- Waiting threads call await() to block until count reaches 0
- Unlike a barrier, a latch is one-shot (cannot be reset)

USE CASES:
- Starting multiple threads simultaneously (count = 1)
- Waiting for N tasks to complete before proceeding
- Initialization synchronization

API COVERED:
- sync.Mutex - Latch state protection
- sync.Cond - Signaling completion
- Atomic countdown
- One-shot semantics
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

// ============================================================================
// COUNTDOWN LATCH IMPLEMENTATION
// ============================================================================

Countdown_Latch :: struct {
    count: int,
    mutex: sync.Mutex,
    zero: sync.Cond,
}

// Initialize latch with count
latch_init :: proc(l: ^Countdown_Latch, count: int) {
    l.count = count
}

// Decrement the count, signal when zero
latch_count_down :: proc(l: ^Countdown_Latch) {
    sync.mutex_lock(&l.mutex)
    defer sync.mutex_unlock(&l.mutex)
    
    if l.count > 0 {
        l.count -= 1
        if l.count == 0 {
            sync.cond_broadcast(&l.zero)
        }
    }
}

// Wait until count reaches zero
latch_await :: proc(l: ^Countdown_Latch) {
    sync.mutex_lock(&l.mutex)
    defer sync.mutex_unlock(&l.mutex)
    
    for l.count > 0 {
        sync.cond_wait(&l.zero, &l.mutex)
    }
}

// Get current count
latch_get_count :: proc(l: ^Countdown_Latch) -> int {
    sync.mutex_lock(&l.mutex)
    defer sync.mutex_unlock(&l.mutex)
    return l.count
}

// ============================================================================
// TEST 1: STARTING GUN (All threads start simultaneously)
// ============================================================================

Race_Data :: struct {
    start_latch: ^Countdown_Latch,
    id: int,
    start_times: ^[4]time.Time,
}

racer_proc :: proc(t: ^thread.Thread) {
    data := cast(^Race_Data)t.data
    
    fmt.printf("[Racer %d] Ready at starting line\n", data.id)
    
    // Wait for the starting gun
    latch_await(data.start_latch)
    
    // Record start time
    data.start_times[data.id] = time.now()
    fmt.printf("[Racer %d] Started!\n", data.id)
    
    // Simulate running
    time.sleep(time.Duration(10 + data.id * 5) * time.Millisecond)
    fmt.printf("[Racer %d] Finished!\n", data.id)
}

// ============================================================================
// TEST 2: WAITING FOR WORKERS TO COMPLETE
// ============================================================================

Worker_Data :: struct {
    done_latch: ^Countdown_Latch,
    id: int,
    work_ms: int,
    result: ^int,
    results_mutex: ^sync.Mutex,
}

worker_proc :: proc(t: ^thread.Thread) {
    data := cast(^Worker_Data)t.data
    
    fmt.printf("[Worker %d] Starting work (%d ms)\n", data.id, data.work_ms)
    
    // Simulate work
    time.sleep(time.Duration(data.work_ms) * time.Millisecond)
    
    // Store result
    sync.mutex_lock(data.results_mutex)
    data.result^ += data.id * 10
    sync.mutex_unlock(data.results_mutex)
    
    fmt.printf("[Worker %d] Done, counting down\n", data.id)
    latch_count_down(data.done_latch)
}

// ============================================================================
// MAIN - Test countdown latch
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 45: Countdown Latch")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Starting Gun (count=1) ---")
    fmt.println()
    fmt.println("All threads wait for a single signal to start")
    fmt.println()
    
    {
        start_latch: Countdown_Latch
        latch_init(&start_latch, 1)  // One count = one signal releases all
        
        start_times: [4]time.Time
        
        racers: [4]^thread.Thread
        datas: [4]Race_Data
        
        // Create and start racers (they'll wait at the latch)
        for i in 0..<4 {
            datas[i] = Race_Data{
                start_latch = &start_latch,
                id = i,
                start_times = &start_times,
            }
            racers[i] = thread.create(racer_proc)
            racers[i].data = &datas[i]
            thread.start(racers[i])
        }
        
        // Give racers time to reach the starting line
        time.sleep(50 * time.Millisecond)
        
        fmt.println("[Main] Firing starting gun!")
        latch_count_down(&start_latch)  // Release all racers
        
        // Wait for all to finish
        for r in racers {
            thread.join(r)
            thread.destroy(r)
        }
        
        // Check that all started at roughly the same time
        max_diff: i64 = 0
        base := start_times[0]
        for i in 1..<4 {
            raw_diff := time.duration_milliseconds(time.diff(base, start_times[i]))
            diff: i64 = i64(raw_diff) if raw_diff >= 0 else i64(-raw_diff)
            if diff > max_diff {
                max_diff = diff
            }
        }
        
        fmt.println()
        fmt.printf("Maximum start time difference: %d ms\n", max_diff)
        
        if max_diff < 20 {  // All started within 20ms of each other
            fmt.println("✓ Test 1 PASSED - All threads started simultaneously!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 2: Waiting for Workers (count=N) ---")
    fmt.println()
    fmt.println("Main thread waits for all workers to complete")
    fmt.println()
    
    {
        done_latch: Countdown_Latch
        latch_init(&done_latch, 3)  // Wait for 3 workers
        
        result := 0
        results_mutex: sync.Mutex
        
        workers: [3]^thread.Thread
        datas: [3]Worker_Data
        
        work_times := [3]int{50, 30, 70}
        
        for i in 0..<3 {
            datas[i] = Worker_Data{
                done_latch = &done_latch,
                id = i + 1,
                work_ms = work_times[i],
                result = &result,
                results_mutex = &results_mutex,
            }
            workers[i] = thread.create(worker_proc)
            workers[i].data = &datas[i]
        }
        
        start := time.now()
        
        // Start all workers
        for w in workers {
            thread.start(w)
        }
        
        fmt.println("[Main] Waiting for all workers...")
        latch_await(&done_latch)
        
        elapsed := time.duration_milliseconds(time.since(start))
        
        fmt.println("[Main] All workers done!")
        
        // Clean up
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        
        // Expected: 10 + 20 + 30 = 60
        expected := 60
        
        fmt.println()
        fmt.printf("Result: %d (expected: %d)\n", result, expected)
        fmt.printf("Time: %d ms\n", int(elapsed))
        
        if result == expected && latch_get_count(&done_latch) == 0 {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 3: Two-Phase Initialization ---")
    fmt.println()
    
    {
        init_latch: Countdown_Latch
        latch_init(&init_latch, 2)
        
        ready_latch: Countdown_Latch
        latch_init(&ready_latch, 1)
        
        initialized := [2]bool{false, false}
        
        // Thread A
        thread_a := thread.create(proc(t: ^thread.Thread) {
            data := cast(^struct {
                init_latch: ^Countdown_Latch,
                ready_latch: ^Countdown_Latch,
                initialized: ^[2]bool,
            })t.data
            
            // Wait for ready signal
            latch_await(data.ready_latch)
            
            // Do initialization
            time.sleep(20 * time.Millisecond)
            data.initialized[0] = true
            fmt.println("[Thread A] Initialized")
            
            // Signal done
            latch_count_down(data.init_latch)
        })
        
        thread_b := thread.create(proc(t: ^thread.Thread) {
            data := cast(^struct {
                init_latch: ^Countdown_Latch,
                ready_latch: ^Countdown_Latch,
                initialized: ^[2]bool,
            })t.data
            
            // Wait for ready signal
            latch_await(data.ready_latch)
            
            // Do initialization
            time.sleep(30 * time.Millisecond)
            data.initialized[1] = true
            fmt.println("[Thread B] Initialized")
            
            // Signal done
            latch_count_down(data.init_latch)
        })
        
        data := struct {
            init_latch: ^Countdown_Latch,
            ready_latch: ^Countdown_Latch,
            initialized: ^[2]bool,
        }{&init_latch, &ready_latch, &initialized}
        
        thread_a.data = &data
        thread_b.data = &data
        
        thread.start(thread_a)
        thread.start(thread_b)
        
        time.sleep(10 * time.Millisecond)
        fmt.println("[Main] Signaling threads to start...")
        latch_count_down(&ready_latch)
        
        fmt.println("[Main] Waiting for initialization...")
        latch_await(&init_latch)
        
        thread.join(thread_a)
        thread.join(thread_b)
        thread.destroy(thread_a)
        thread.destroy(thread_b)
        
        if initialized[0] && initialized[1] {
            fmt.println("✓ Test 3 PASSED - Two-phase init works!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Countdown Latch Pattern ---")
    fmt.println()
    fmt.println("vs Barrier:")
    fmt.println("  - Latch: One-shot, cannot reset")
    fmt.println("  - Barrier: Reusable, threads wait and then all proceed")
    fmt.println()
    fmt.println("vs Wait Group:")
    fmt.println("  - Similar functionality")
    fmt.println("  - Wait group typically allows dynamic add/done")
    fmt.println()
    fmt.println("Use cases:")
    fmt.println("  - count=1: Starting gun (release many threads)")
    fmt.println("  - count=N: Wait for N completions")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.printf("Tests passed: %d/3\n", tests_passed)
    if tests_passed == 3 {
        fmt.println("✓ All tests PASSED!")
    } else {
        fmt.println("✗ Some tests FAILED!")
    }
    fmt.println()
    fmt.println("Example 45 completed!")
}
