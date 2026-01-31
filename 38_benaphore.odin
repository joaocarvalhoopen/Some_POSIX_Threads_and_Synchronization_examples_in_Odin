/*
    Example 38: Benaphore - Efficient Mutex
    =========================================
    
    A benaphore (binary + semaphore) is an optimized mutex that
    avoids syscalls in the uncontended case.
    
    KEY CONCEPTS:
    -------------
    1. sync.Benaphore - Efficient mutual exclusion
    2. benaphore_lock() - Fast lock (no syscall if uncontended)
    3. benaphore_unlock() - Release lock
    4. benaphore_try_lock() - Non-blocking attempt
    
    HOW IT WORKS:
    -------------
    - Uses atomic counter + semaphore
    - If counter was 0, lock acquired without semaphore
    - If counter > 0, another thread has lock, wait on semaphore
    - Faster than OS mutex in low-contention scenarios
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// PROTECTED COUNTER
// ============================================================================
Protected_Counter :: struct {
    benaphore: sync.Benaphore,
    value:     int,
}

counter_increment :: proc(c: ^Protected_Counter) {
    sync.benaphore_lock(&c.benaphore)
    defer sync.benaphore_unlock(&c.benaphore)
    
    c.value += 1
}

counter_get :: proc(c: ^Protected_Counter) -> int {
    sync.benaphore_lock(&c.benaphore)
    defer sync.benaphore_unlock(&c.benaphore)
    
    return c.value
}

benaphore_worker :: proc(t: ^thread.Thread) {
    counter := cast(^Protected_Counter)t.data
    id := t.user_index
    
    for i in 0..<1000 {
        counter_increment(counter)
    }
    
    fmt.printf("[Worker %d] Completed 1000 increments\n", id)
}

// ============================================================================
// COMPARE WITH REGULAR MUTEX
// ============================================================================
Mutex_Counter :: struct {
    mutex: sync.Mutex,
    value: int,
}

mutex_worker :: proc(t: ^thread.Thread) {
    counter := cast(^Mutex_Counter)t.data
    
    for _ in 0..<1000 {
        sync.mutex_lock(&counter.mutex)
        counter.value += 1
        sync.mutex_unlock(&counter.mutex)
    }
}

// ============================================================================
// TRY LOCK EXAMPLE
// ============================================================================
Try_Lock_Data :: struct {
    benaphore:    sync.Benaphore,
    acquired:     int,
    failed:       int,
}

try_lock_worker :: proc(t: ^thread.Thread) {
    data := cast(^Try_Lock_Data)t.data
    id := t.user_index
    
    for _ in 0..<100 {
        if sync.benaphore_try_lock(&data.benaphore) {
            sync.atomic_add(&data.acquired, 1)
            time.sleep(1 * time.Millisecond)
            sync.benaphore_unlock(&data.benaphore)
        } else {
            sync.atomic_add(&data.failed, 1)
        }
        time.sleep(500 * time.Microsecond)
    }
    
    fmt.printf("[Worker %d] Done\n", id)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 38: Benaphore - Efficient Mutex")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Basic benaphore usage
    // ========================================================================
    fmt.println("--- Test 1: Basic Benaphore Usage ---")
    fmt.println()
    
    {
        counter: Protected_Counter
        
        threads: [4]^thread.Thread
        for i in 0..<4 {
            threads[i] = thread.create(benaphore_worker)
            threads[i].data = &counter
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        expected := 4 * 1000
        fmt.printf("\nFinal counter: %d (expected: %d)\n", counter.value, expected)
        
        if counter.value == expected {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Performance comparison
    // ========================================================================
    fmt.println("--- Test 2: Performance Comparison ---")
    fmt.println()
    
    {
        NUM_THREADS :: 4
        INCREMENTS :: 1000  // Use same as mutex_worker
        
        // Benaphore timing
        ben_counter: Protected_Counter
        ben_start := time.now()
        
        ben_threads: [NUM_THREADS]^thread.Thread
        for i in 0..<NUM_THREADS {
            ben_threads[i] = thread.create(benaphore_worker)
            ben_threads[i].data = &ben_counter
            ben_threads[i].user_index = i + 1
            thread.start(ben_threads[i])
        }
        
        for t in ben_threads do thread.join(t)
        for t in ben_threads do thread.destroy(t)
        
        ben_time := time.diff(ben_start, time.now())
        
        // Mutex timing
        mutex_counter: Mutex_Counter
        mutex_start := time.now()
        
        mutex_threads: [NUM_THREADS]^thread.Thread
        for i in 0..<NUM_THREADS {
            mutex_threads[i] = thread.create(mutex_worker)
            mutex_threads[i].data = &mutex_counter
            thread.start(mutex_threads[i])
        }
        
        for t in mutex_threads do thread.join(t)
        for t in mutex_threads do thread.destroy(t)
        
        mutex_time := time.diff(mutex_start, time.now())
        
        expected := NUM_THREADS * INCREMENTS
        
        fmt.printf("Benaphore: %v (count: %d)\n", ben_time, ben_counter.value)
        fmt.printf("Mutex:     %v (count: %d)\n", mutex_time, mutex_counter.value)
        
        if ben_counter.value == expected && mutex_counter.value == expected {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Try lock
    // ========================================================================
    fmt.println("--- Test 3: Try Lock ---")
    fmt.println()
    
    {
        data: Try_Lock_Data
        
        threads: [3]^thread.Thread
        for i in 0..<3 {
            threads[i] = thread.create(try_lock_worker)
            threads[i].data = &data
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        total := data.acquired + data.failed
        fmt.printf("\nAttempts: %d, Acquired: %d, Failed: %d\n",
                   total, data.acquired, data.failed)
        
        if data.acquired > 0 && data.failed > 0 && total == 300 {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Benaphore Explanation ---")
    fmt.println()
    fmt.println("Structure: atomic counter + semaphore")
    fmt.println()
    fmt.println("Lock:")
    fmt.println("  1. Atomically increment counter")
    fmt.println("  2. If was 0: lock acquired (fast path)")
    fmt.println("  3. If was > 0: wait on semaphore (slow path)")
    fmt.println()
    fmt.println("Unlock:")
    fmt.println("  1. Atomically decrement counter")
    fmt.println("  2. If was > 1: post to semaphore (wake waiter)")
    fmt.println()
    fmt.println("Advantages:")
    fmt.println("  - No syscall in uncontended case")
    fmt.println("  - Faster than OS mutex when contention is low")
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
    fmt.println("Example 38 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Benaphore = atomic counter + semaphore
    2. Fast path avoids syscall when uncontended
    3. Slower path uses semaphore for blocking
    4. try_lock for non-blocking attempts
    5. Good for low-contention scenarios
    6. Similar API to regular mutex
*/
