/*
    Example 11: Mutex Try Lock - Non-Blocking Lock Attempts
    ========================================================
    
    This example demonstrates mutex_try_lock(), which attempts to acquire
    a lock without blocking if it's already held.
    
    KEY CONCEPTS:
    -------------
    1. sync.mutex_try_lock() - Attempt to lock without blocking
    2. Returns true if lock acquired, false if already held
    3. Use cases: avoiding deadlock, implementing timeouts, busy work
    4. Combining try_lock with fallback strategies
    
    WHEN TO USE try_lock():
    -----------------------
    - When you can do other useful work if the lock isn't available
    - When implementing lock hierarchies to avoid deadlock
    - When you need to implement a timeout pattern
    - When you want to check if a resource is busy
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// SHARED DATA
// ============================================================================
Resource :: struct {
    data:  int,
    mutex: sync.Mutex,
    name:  string,
}

// ============================================================================
// EXAMPLE 1: Simple try_lock usage
// ============================================================================
try_access :: proc(r: ^Resource, thread_id: int) -> bool {
    // Try to acquire the lock without blocking
    if sync.mutex_try_lock(&r.mutex) {
        // SUCCESS: We got the lock!
        fmt.printf("[Thread %d] Acquired lock on '%s', data = %d\n",
                   thread_id, r.name, r.data)
        r.data += 1
        time.sleep(10 * time.Millisecond)  // Hold the lock briefly
        sync.mutex_unlock(&r.mutex)
        return true
    } else {
        // FAILED: Lock is held by another thread
        fmt.printf("[Thread %d] Could not acquire lock on '%s' (busy)\n",
                   thread_id, r.name)
        return false
    }
}

// ============================================================================
// EXAMPLE 2: Try with fallback work
// ============================================================================
// When the lock isn't available, do something else instead of waiting
try_with_fallback :: proc(r: ^Resource, fallback_count: ^int, thread_id: int) {
    if sync.mutex_try_lock(&r.mutex) {
        // Got the lock - do the important work
        r.data += 10
        sync.mutex_unlock(&r.mutex)
    } else {
        // Lock busy - do fallback work instead of waiting
        sync.atomic_add(fallback_count, 1)
    }
}

// ============================================================================
// EXAMPLE 3: Spin-retry with try_lock
// ============================================================================
// Try multiple times with brief pauses
try_with_retry :: proc(r: ^Resource, max_retries: int, thread_id: int) -> bool {
    for attempt in 0..<max_retries {
        if sync.mutex_try_lock(&r.mutex) {
            fmt.printf("[Thread %d] Got lock after %d attempts\n", 
                       thread_id, attempt + 1)
            r.data += 100
            sync.mutex_unlock(&r.mutex)
            return true
        }
        // Brief pause before retry - use sleep for more reliable timing
        time.sleep(1 * time.Millisecond)
    }
    fmt.printf("[Thread %d] Failed to get lock after %d attempts\n",
               thread_id, max_retries)
    return false
}

// ============================================================================
// Thread procedures
// ============================================================================
simple_try_worker :: proc(t: ^thread.Thread) {
    resource := cast(^Resource)t.data
    thread_id := t.user_index
    
    for _ in 0..<5 {
        try_access(resource, thread_id)
        time.sleep(5 * time.Millisecond)
    }
}

Fallback_Data :: struct {
    resource:       ^Resource,
    fallback_count: ^int,
}

fallback_worker :: proc(t: ^thread.Thread) {
    data := cast(^Fallback_Data)t.data
    thread_id := t.user_index
    
    for _ in 0..<100 {
        try_with_fallback(data.resource, data.fallback_count, thread_id)
        thread.yield()
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 11: Mutex Try Lock - Non-Blocking Lock Attempts")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Basic try_lock behavior
    // ========================================================================
    fmt.println("--- Test 1: Basic try_lock() Behavior ---")
    fmt.println()
    
    {
        resource := Resource{data = 0, name = "SharedData"}
        threads: [3]^thread.Thread
        
        for i in 0..<3 {
            threads[i] = thread.create(simple_try_worker)
            threads[i].data = &resource
            threads[i].user_index = i + 1
        }
        
        for t in threads do thread.start(t)
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("\nFinal data value: %d\n", resource.data)
        fmt.println("(Some increments may have been skipped due to try_lock failures)")
        
        if resource.data > 0 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: try_lock with fallback work
    // ========================================================================
    fmt.println("--- Test 2: try_lock() with Fallback Work ---")
    fmt.println()
    
    {
        resource := Resource{data = 0, name = "Counter"}
        fallback_count: int = 0
        
        fb_data := Fallback_Data{
            resource       = &resource,
            fallback_count = &fallback_count,
        }
        
        threads: [4]^thread.Thread
        for i in 0..<4 {
            threads[i] = thread.create(fallback_worker)
            threads[i].data = &fb_data
            threads[i].user_index = i + 1
        }
        
        for t in threads do thread.start(t)
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        total_attempts := 4 * 100  // 4 threads × 100 attempts each
        successful := resource.data / 10  // Each success adds 10
        
        fmt.printf("Total attempts: %d\n", total_attempts)
        fmt.printf("Successful locks: %d (added %d to data)\n", successful, resource.data)
        fmt.printf("Fallback work done: %d times\n", fallback_count)
        fmt.printf("Verification: %d + %d = %d ✓\n", 
                   successful, fallback_count, successful + fallback_count)
        
        // All attempts should either succeed or do fallback
        if successful + fallback_count == total_attempts {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: try_lock with retry
    // ========================================================================
    fmt.println("--- Test 3: try_lock() with Retry ---")
    fmt.println()
    
    {
        resource := Resource{data = 0, name = "RetryResource"}
        
        // One thread holds the lock
        holder :: proc(t: ^thread.Thread) {
            r := cast(^Resource)t.data
            sync.mutex_lock(&r.mutex)
            fmt.println("[Holder] Holding lock for 50ms...")
            time.sleep(50 * time.Millisecond)
            sync.mutex_unlock(&r.mutex)
            fmt.println("[Holder] Released lock")
        }
        
        // Another thread tries with retries
        retry_worker :: proc(t: ^thread.Thread) {
            r := cast(^Resource)t.data
            time.sleep(10 * time.Millisecond)  // Let holder grab lock first
            try_with_retry(r, 100, 2)  // Up to 100 retries
        }
        
        t_holder := thread.create(holder)
        t_holder.data = &resource
        
        t_retry := thread.create(retry_worker)
        t_retry.data = &resource
        
        thread.start(t_holder)
        thread.start(t_retry)
        
        thread.join(t_holder)
        thread.join(t_retry)
        
        thread.destroy(t_holder)
        thread.destroy(t_retry)
        
        // The retry worker should have eventually succeeded
        if resource.data == 100 {
            fmt.println("✓ Test 3 PASSED - Retry eventually succeeded")
            tests_passed += 1
        } else {
            fmt.printf("✗ Test 3 FAILED - data = %d (expected 100)\n", resource.data)
        }
    }
    fmt.println()
    
    // ========================================================================
    // COMPARISON: lock vs try_lock
    // ========================================================================
    fmt.println("--- Comparison: mutex_lock() vs mutex_try_lock() ---")
    fmt.println()
    fmt.println("mutex_lock():")
    fmt.println("  - BLOCKS until lock is available")
    fmt.println("  - Guaranteed to acquire lock eventually")
    fmt.println("  - Use when you MUST have the lock")
    fmt.println()
    fmt.println("mutex_try_lock():")
    fmt.println("  - Returns IMMEDIATELY (never blocks)")
    fmt.println("  - Returns true if lock acquired, false if busy")
    fmt.println("  - Use when you can do other work if lock unavailable")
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
    fmt.println("Example 11 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 11: Mutex Try Lock - Non-Blocking Lock Attempts
    ============================================================
    
    --- Test 1: Basic try_lock() Behavior ---
    
    [Thread 1] Acquired lock on 'SharedData', data = 0
    [Thread 2] Could not acquire lock on 'SharedData' (busy)
    ...
    
    Final data value: N
    ✓ Test 1 PASSED
    
    --- Test 2: try_lock() with Fallback Work ---
    
    Total attempts: 400
    Successful locks: X (added X0 to data)
    Fallback work done: Y times
    ✓ Test 2 PASSED
    
    --- Test 3: try_lock() with Retry ---
    
    [Holder] Holding lock for 50ms...
    [Thread 2] Got lock after N attempts
    [Holder] Released lock
    ✓ Test 3 PASSED
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 3/3
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. try_lock() never blocks - returns immediately
    2. Returns true if lock acquired, false if busy
    3. Use for implementing "try or do something else" patterns
    4. Useful for avoiding deadlock in complex locking scenarios
    5. Can combine with retry logic for timeout-like behavior
    6. Don't forget to unlock if try_lock returns true!
*/
