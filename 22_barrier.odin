/*
    Example 22: Barrier - Synchronizing Thread Phases
    ==================================================
    
    This example demonstrates barriers, which synchronize threads at
    a common point before any can proceed.
    
    KEY CONCEPTS:
    -------------
    1. sync.Barrier - Barrier type
    2. barrier_init() - Initialize with thread count
    3. barrier_wait() - Wait until all threads arrive
    4. Reusable barriers - Can be used multiple times
    5. Leader election - One thread returns true from wait
    
    WHAT IS A BARRIER?
    ------------------
    A barrier is a synchronization point where threads wait until ALL
    threads have reached that point. Only then do they all proceed.
    
    Think of it like a starting line: everyone must be ready before
    the race starts.
    
    USE CASES:
    ----------
    - Parallel algorithms with phases
    - Simulation steps that must sync
    - Parallel initialization
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// EXAMPLE 1: Simple barrier synchronization
// ============================================================================
NUM_RUNNERS :: 4

Race_Data :: struct {
    barrier: sync.Barrier,
    ready:   [NUM_RUNNERS]bool,
    started: [NUM_RUNNERS]bool,
}

runner_proc :: proc(t: ^thread.Thread) {
    data := cast(^Race_Data)t.data
    id := t.user_index
    
    // Preparation phase
    fmt.printf("[Runner %d] Getting ready...\n", id)
    time.sleep(time.Duration(20 + id * 10) * time.Millisecond)
    
    sync.atomic_store(&data.ready[id - 1], true)
    fmt.printf("[Runner %d] Ready at the starting line!\n", id)
    
    // Wait for all runners
    sync.barrier_wait(&data.barrier)
    
    // All runners start together
    sync.atomic_store(&data.started[id - 1], true)
    fmt.printf("[Runner %d] GO! Running!\n", id)
}

// ============================================================================
// EXAMPLE 2: Multi-phase computation
// ============================================================================
PHASE_COUNT :: 3
WORKER_COUNT :: 3

Phase_Data :: struct {
    barrier:      sync.Barrier,
    phase_values: [WORKER_COUNT]int,
    mutex:        sync.Mutex,
}

phase_worker :: proc(t: ^thread.Thread) {
    data := cast(^Phase_Data)t.data
    id := t.user_index
    
    for phase in 1..=PHASE_COUNT {
        // Do work for this phase
        sync.mutex_lock(&data.mutex)
        data.phase_values[id - 1] = phase * id
        sync.mutex_unlock(&data.mutex)
        
        fmt.printf("[Worker %d] Phase %d: computed value = %d\n",
                   id, phase, phase * id)
        
        // Wait for all workers to complete this phase
        is_leader := sync.barrier_wait(&data.barrier)
        
        if is_leader {
            // Only one thread (the leader) does the summary
            total := 0
            for v in data.phase_values do total += v
            fmt.printf(">>> Phase %d complete! Sum = %d <<<\n", phase, total)
        }
        
        // Wait again before starting next phase
        sync.barrier_wait(&data.barrier)
    }
}

// ============================================================================
// EXAMPLE 3: Parallel initialization
// ============================================================================
Init_Data :: struct {
    barrier:    sync.Barrier,
    subsystems: [3]bool,
}

init_worker :: proc(t: ^thread.Thread) {
    data := cast(^Init_Data)t.data
    subsystem := t.user_index
    
    names := [3]string{"Database", "Network", "Cache"}
    
    fmt.printf("[%s] Initializing...\n", names[subsystem - 1])
    time.sleep(time.Duration(30 * subsystem) * time.Millisecond)
    
    sync.atomic_store(&data.subsystems[subsystem - 1], true)
    fmt.printf("[%s] Ready!\n", names[subsystem - 1])
    
    // Wait for all subsystems
    sync.barrier_wait(&data.barrier)
    
    fmt.printf("[%s] All systems go!\n", names[subsystem - 1])
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 22: Barrier - Synchronizing Thread Phases")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Race start synchronization
    // ========================================================================
    fmt.println("--- Test 1: Race Start Synchronization ---")
    fmt.println()
    
    {
        data: Race_Data
        sync.barrier_init(&data.barrier, NUM_RUNNERS)
        
        threads: [NUM_RUNNERS]^thread.Thread
        
        for i in 0..<NUM_RUNNERS {
            threads[i] = thread.create(runner_proc)
            threads[i].data = &data
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        // Verify all started
        all_started := true
        for started in data.started {
            if !started do all_started = false
        }
        
        if all_started {
            fmt.println("✓ Test 1 PASSED - All runners started together!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Multi-phase computation
    // ========================================================================
    fmt.println("--- Test 2: Multi-Phase Computation ---")
    fmt.println()
    
    {
        data: Phase_Data
        sync.barrier_init(&data.barrier, WORKER_COUNT)
        
        threads: [WORKER_COUNT]^thread.Thread
        
        for i in 0..<WORKER_COUNT {
            threads[i] = thread.create(phase_worker)
            threads[i].data = &data
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        // Final values should be from phase 3
        expected := [WORKER_COUNT]int{3, 6, 9}  // phase 3 * id
        all_correct := true
        for i in 0..<WORKER_COUNT {
            if data.phase_values[i] != expected[i] do all_correct = false
        }
        
        if all_correct {
            fmt.println("✓ Test 2 PASSED - All phases completed correctly!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Parallel initialization
    // ========================================================================
    fmt.println("--- Test 3: Parallel Initialization ---")
    fmt.println()
    
    {
        data: Init_Data
        sync.barrier_init(&data.barrier, 3)
        
        threads: [3]^thread.Thread
        
        for i in 0..<3 {
            threads[i] = thread.create(init_worker)
            threads[i].data = &data
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        all_init := true
        for sub in data.subsystems {
            if !sub do all_init = false
        }
        
        if all_init {
            fmt.println("✓ Test 3 PASSED - All subsystems initialized!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // BARRIER EXPLANATION
    // ========================================================================
    fmt.println("--- How Barriers Work ---")
    fmt.println()
    fmt.println("1. Initialize barrier with N (number of participants)")
    fmt.println("2. Each thread calls barrier_wait()")
    fmt.println("3. First N-1 threads block")
    fmt.println("4. Nth thread arrives, all threads unblock")
    fmt.println("5. Barrier resets automatically for next use")
    fmt.println()
    fmt.println("Leader election:")
    fmt.println("  barrier_wait() returns true for exactly ONE thread")
    fmt.println("  Use this for summary/aggregation after phases")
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
    fmt.println("Example 22 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Barriers synchronize all threads at a point
    2. All threads must call wait() before any can proceed
    3. Barriers are reusable (auto-reset after release)
    4. barrier_wait() returns true for exactly one thread (leader)
    5. Great for phased algorithms and parallel initialization
    6. Initialize with exact number of participating threads
*/
