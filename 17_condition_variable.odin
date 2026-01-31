/*
    Example 17: Condition Variable - Wait and Signal Pattern
    =========================================================
    
    This example demonstrates condition variables, which allow threads
    to wait for specific conditions to become true.
    
    KEY CONCEPTS:
    -------------
    1. sync.Cond - Condition variable type
    2. cond_wait() - Wait for a condition (releases mutex while waiting)
    3. cond_signal() - Wake up ONE waiting thread
    4. cond_broadcast() - Wake up ALL waiting threads
    5. The wait-loop pattern (spurious wakeups)
    
    WHAT IS A CONDITION VARIABLE?
    -----------------------------
    A condition variable allows a thread to sleep until a particular
    condition is true. It works together with a mutex:
    
    1. Lock the mutex
    2. Check the condition
    3. If false, wait (automatically releases mutex)
    4. When signaled, reacquire mutex and recheck condition
    5. If true, proceed; if false, wait again
    
    WHY USE CONDITION VARIABLES?
    ----------------------------
    Without condition variables, you'd have to "busy-wait" (spin in a loop
    repeatedly checking the condition), which wastes CPU. Condition variables
    let the thread sleep efficiently until the condition might be true.
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// EXAMPLE 1: Simple Signal/Wait
// ============================================================================
Simple_Signal :: struct {
    ready: bool,
    mutex: sync.Mutex,
    cond:  sync.Cond,
}

waiter_proc :: proc(t: ^thread.Thread) {
    sig := cast(^Simple_Signal)t.data
    worker_id := t.user_index
    
    fmt.printf("[Waiter %d] Waiting for signal...\n", worker_id)
    
    sync.mutex_lock(&sig.mutex)
    
    // THE WAIT LOOP PATTERN
    // We must use a loop because of "spurious wakeups" -
    // the thread might wake up even though no one signaled.
    // Always recheck the condition after waking.
    for !sig.ready {
        // cond_wait: releases mutex, sleeps, reacquires mutex when signaled
        sync.cond_wait(&sig.cond, &sig.mutex)
    }
    
    fmt.printf("[Waiter %d] Received signal, proceeding!\n", worker_id)
    sync.mutex_unlock(&sig.mutex)
}

signaler_proc :: proc(t: ^thread.Thread) {
    sig := cast(^Simple_Signal)t.data
    
    // Simulate some work before signaling
    time.sleep(50 * time.Millisecond)
    
    fmt.println("[Signaler] Setting ready flag and signaling...")
    
    sync.mutex_lock(&sig.mutex)
    sig.ready = true
    sync.mutex_unlock(&sig.mutex)
    
    // Signal ONE waiting thread
    sync.cond_signal(&sig.cond)
    
    fmt.println("[Signaler] Signal sent!")
}

// ============================================================================
// EXAMPLE 2: Broadcast to all waiters
// ============================================================================
Broadcast_Signal :: struct {
    go_flag:       bool,
    waiters_ready: int,
    mutex:         sync.Mutex,
    cond:          sync.Cond,
}

broadcast_waiter :: proc(t: ^thread.Thread) {
    sig := cast(^Broadcast_Signal)t.data
    worker_id := t.user_index
    
    sync.mutex_lock(&sig.mutex)
    sig.waiters_ready += 1
    fmt.printf("[Worker %d] Ready and waiting...\n", worker_id)
    
    for !sig.go_flag {
        sync.cond_wait(&sig.cond, &sig.mutex)
    }
    
    fmt.printf("[Worker %d] GO! Starting work!\n", worker_id)
    sync.mutex_unlock(&sig.mutex)
}

broadcast_starter :: proc(t: ^thread.Thread) {
    sig := cast(^Broadcast_Signal)t.data
    expected_waiters := t.user_index
    
    // Wait for all workers to be ready
    sync.mutex_lock(&sig.mutex)
    for sig.waiters_ready < expected_waiters {
        sync.mutex_unlock(&sig.mutex)
        time.sleep(10 * time.Millisecond)
        sync.mutex_lock(&sig.mutex)
    }
    sync.mutex_unlock(&sig.mutex)
    
    fmt.println("[Starter] All workers ready, broadcasting GO signal!")
    
    sync.mutex_lock(&sig.mutex)
    sig.go_flag = true
    sync.mutex_unlock(&sig.mutex)
    
    // Wake up ALL waiting threads
    sync.cond_broadcast(&sig.cond)
}

// ============================================================================
// EXAMPLE 3: Wait with timeout
// ============================================================================
timeout_waiter :: proc(t: ^thread.Thread) {
    sig := cast(^Simple_Signal)t.data
    
    fmt.println("[Timeout Waiter] Waiting with 100ms timeout...")
    
    sync.mutex_lock(&sig.mutex)
    
    for !sig.ready {
        // Wait with timeout - returns false if timeout expired
        if !sync.cond_wait_with_timeout(&sig.cond, &sig.mutex, 100 * time.Millisecond) {
            fmt.println("[Timeout Waiter] Timeout expired!")
            sync.mutex_unlock(&sig.mutex)
            return
        }
    }
    
    fmt.println("[Timeout Waiter] Condition became true!")
    sync.mutex_unlock(&sig.mutex)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 17: Condition Variable - Wait and Signal Pattern")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Simple signal/wait
    // ========================================================================
    fmt.println("--- Test 1: Simple Signal/Wait ---")
    fmt.println()
    
    {
        sig := Simple_Signal{ready = false}
        
        waiter := thread.create(waiter_proc)
        waiter.data = &sig
        waiter.user_index = 1
        
        signaler := thread.create(signaler_proc)
        signaler.data = &sig
        
        thread.start(waiter)
        thread.start(signaler)
        
        thread.join(waiter)
        thread.join(signaler)
        
        thread.destroy(waiter)
        thread.destroy(signaler)
        
        if sig.ready {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Broadcast to multiple waiters
    // ========================================================================
    fmt.println("--- Test 2: Broadcast to Multiple Waiters ---")
    fmt.println()
    
    {
        NUM_WORKERS :: 4
        sig := Broadcast_Signal{go_flag = false, waiters_ready = 0}
        
        workers: [NUM_WORKERS]^thread.Thread
        starter: ^thread.Thread
        
        for i in 0..<NUM_WORKERS {
            workers[i] = thread.create(broadcast_waiter)
            workers[i].data = &sig
            workers[i].user_index = i + 1
            thread.start(workers[i])
        }
        
        // Give workers time to reach wait state
        time.sleep(50 * time.Millisecond)
        
        starter = thread.create(broadcast_starter)
        starter.data = &sig
        starter.user_index = NUM_WORKERS
        thread.start(starter)
        
        // Wait for all to complete
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        thread.join(starter)
        thread.destroy(starter)
        
        if sig.go_flag && sig.waiters_ready == NUM_WORKERS {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Wait with timeout
    // ========================================================================
    fmt.println("--- Test 3: Wait with Timeout ---")
    fmt.println()
    
    {
        sig := Simple_Signal{ready = false}
        
        waiter := thread.create(timeout_waiter)
        waiter.data = &sig
        
        thread.start(waiter)
        thread.join(waiter)
        thread.destroy(waiter)
        
        // Signal never came, timeout should have occurred
        if !sig.ready {
            fmt.println("✓ Test 3 PASSED - Timeout worked correctly")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // THE WAIT PATTERN EXPLAINED
    // ========================================================================
    fmt.println("--- The Condition Variable Wait Pattern ---")
    fmt.println()
    fmt.println("CORRECT pattern (always use a loop):")
    fmt.println("  mutex_lock(&mutex)")
    fmt.println("  while (!condition) {")
    fmt.println("      cond_wait(&cond, &mutex)")
    fmt.println("  }")
    fmt.println("  // ... do work ...")
    fmt.println("  mutex_unlock(&mutex)")
    fmt.println()
    fmt.println("WHY a loop?")
    fmt.println("  - Spurious wakeups can occur")
    fmt.println("  - Another thread might change condition before you run")
    fmt.println("  - ALWAYS recheck the condition after waking")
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
    fmt.println("Example 17 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Condition variables let threads wait efficiently for conditions
    2. Always use with a mutex (cond_wait releases/reacquires it)
    3. Always use a LOOP to check the condition (spurious wakeups)
    4. cond_signal() wakes ONE thread, cond_broadcast() wakes ALL
    5. Use cond_wait_with_timeout() for timed waits
    6. The signaling thread should update the condition inside the mutex
*/
