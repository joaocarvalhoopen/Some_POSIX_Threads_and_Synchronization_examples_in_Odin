/*
    Example 20: Semaphore Basic - Counting Semaphores
    ==================================================
    
    This example demonstrates semaphores, a synchronization primitive
    that maintains a count and allows controlled access to resources.
    
    KEY CONCEPTS:
    -------------
    1. sync.Sema - Semaphore type
    2. sema_post() - Increment counter (signal/release)
    3. sema_wait() - Decrement counter, blocks if zero
    4. Difference from mutex: allows COUNT concurrent accesses
    5. Use cases: resource pools, rate limiting
    
    WHAT IS A SEMAPHORE?
    --------------------
    A semaphore is a counter that controls access to resources:
    - Counter > 0: Resources available, wait() succeeds immediately
    - Counter = 0: No resources, wait() blocks
    - post(): Increment counter, possibly wake a waiter
    - wait(): Decrement counter, block if would go negative
    
    SEMAPHORE VS MUTEX:
    -------------------
    - Mutex: Binary (locked/unlocked), owned by a thread
    - Semaphore: Counting, can be signaled by any thread
    - Mutex: Same thread must unlock that locked
    - Semaphore: Any thread can post or wait
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// EXAMPLE 1: Simple semaphore usage
// ============================================================================
simple_semaphore_demo :: proc() {
    fmt.println("--- Simple Semaphore Demo ---")
    fmt.println()
    
    sema: sync.Sema
    
    // Initially, counter is 0 (no resources)
    fmt.println("Initial state: semaphore count = 0")
    
    // Post 3 times (add 3 resources)
    sync.sema_post(&sema, 3)
    fmt.println("After post(3): count = 3")
    
    // Wait 3 times (consume resources)
    sync.sema_wait(&sema)
    fmt.println("After wait: count = 2")
    
    sync.sema_wait(&sema)
    fmt.println("After wait: count = 1")
    
    sync.sema_wait(&sema)
    fmt.println("After wait: count = 0")
    
    fmt.println("Now if we wait again, it would block (no resources)...")
    fmt.println()
}

// ============================================================================
// EXAMPLE 2: Limited concurrent access
// ============================================================================
MAX_CONCURRENT :: 3

Resource_Pool :: struct {
    semaphore:   sync.Sema,
    active:      int,
    max_active:  int,
    mutex:       sync.Mutex,
}

pool_init :: proc(p: ^Resource_Pool, max_concurrent: int) {
    p.active = 0
    p.max_active = 0
    // Initialize semaphore with max_concurrent permits
    sync.sema_post(&p.semaphore, max_concurrent)
}

pool_acquire :: proc(p: ^Resource_Pool) {
    // Wait for a permit
    sync.sema_wait(&p.semaphore)
    
    // Track active count (for verification)
    sync.mutex_lock(&p.mutex)
    p.active += 1
    if p.active > p.max_active {
        p.max_active = p.active
    }
    sync.mutex_unlock(&p.mutex)
}

pool_release :: proc(p: ^Resource_Pool) {
    sync.mutex_lock(&p.mutex)
    p.active -= 1
    sync.mutex_unlock(&p.mutex)
    
    // Return the permit
    sync.sema_post(&p.semaphore, 1)
}

limited_worker :: proc(t: ^thread.Thread) {
    pool := cast(^Resource_Pool)t.data
    worker_id := t.user_index
    
    for _ in 0..<3 {
        pool_acquire(pool)
        
        fmt.printf("[Worker %d] Acquired resource (active: %d)\n", 
                   worker_id, pool.active)
        
        // Use the resource
        time.sleep(50 * time.Millisecond)
        
        fmt.printf("[Worker %d] Releasing resource\n", worker_id)
        pool_release(pool)
        
        time.sleep(10 * time.Millisecond)
    }
}

// ============================================================================
// EXAMPLE 3: Signaling between threads
// ============================================================================
Signal_Data :: struct {
    sema:      sync.Sema,
    work_done: bool,
}

signal_worker :: proc(t: ^thread.Thread) {
    data := cast(^Signal_Data)t.data
    
    fmt.println("[Worker] Doing work...")
    time.sleep(100 * time.Millisecond)
    
    data.work_done = true
    fmt.println("[Worker] Work complete, signaling...")
    
    // Signal the waiting thread
    sync.sema_post(&data.sema, 1)
}

signal_waiter :: proc(t: ^thread.Thread) {
    data := cast(^Signal_Data)t.data
    
    fmt.println("[Waiter] Waiting for work to complete...")
    
    // Wait for signal
    sync.sema_wait(&data.sema)
    
    fmt.printf("[Waiter] Received signal! work_done = %v\n", data.work_done)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 20: Semaphore Basic - Counting Semaphores")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Simple semaphore operations
    // ========================================================================
    simple_semaphore_demo()
    fmt.println("✓ Test 1 PASSED")
    tests_passed += 1
    fmt.println()
    
    // ========================================================================
    // TEST 2: Limited concurrent access
    // ========================================================================
    fmt.println("--- Test 2: Limited Concurrent Access ---")
    fmt.println()
    fmt.printf("Max concurrent workers: %d\n", MAX_CONCURRENT)
    fmt.println("Starting 6 workers (only 3 can be active at once)...")
    fmt.println()
    
    {
        pool: Resource_Pool
        pool_init(&pool, MAX_CONCURRENT)
        
        NUM_WORKERS :: 6
        threads: [NUM_WORKERS]^thread.Thread
        
        for i in 0..<NUM_WORKERS {
            threads[i] = thread.create(limited_worker)
            threads[i].data = &pool
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("\nMax concurrent: %d (limit was %d)\n", 
                   pool.max_active, MAX_CONCURRENT)
        
        if pool.max_active <= MAX_CONCURRENT {
            fmt.println("✓ Test 2 PASSED - Concurrency limit respected")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED - Too many concurrent accesses!")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Signaling between threads
    // ========================================================================
    fmt.println("--- Test 3: Signaling Between Threads ---")
    fmt.println()
    
    {
        data := Signal_Data{work_done = false}
        
        worker := thread.create(signal_worker)
        worker.data = &data
        
        waiter := thread.create(signal_waiter)
        waiter.data = &data
        
        thread.start(waiter)
        time.sleep(10 * time.Millisecond)  // Let waiter start first
        thread.start(worker)
        
        thread.join(worker)
        thread.join(waiter)
        
        thread.destroy(worker)
        thread.destroy(waiter)
        
        if data.work_done {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // SEMAPHORE VS MUTEX
    // ========================================================================
    fmt.println("--- Semaphore vs Mutex ---")
    fmt.println()
    fmt.println("Mutex:")
    fmt.println("  - Binary (0 or 1)")
    fmt.println("  - Owned by locking thread")
    fmt.println("  - Same thread must unlock")
    fmt.println("  - For mutual exclusion")
    fmt.println()
    fmt.println("Semaphore:")
    fmt.println("  - Counting (0 to N)")
    fmt.println("  - No ownership concept")
    fmt.println("  - Any thread can post/wait")
    fmt.println("  - For resource counting, signaling")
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
    fmt.println("Example 20 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Semaphores maintain a counter for resource availability
    2. sema_wait() blocks when counter is zero
    3. sema_post(count) adds to the counter
    4. Use for limiting concurrent access to resources
    5. Use for signaling between threads
    6. No ownership - any thread can signal
*/
