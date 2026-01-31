/*
============================================================================
Example 44: Token Bucket Rate Limiter
============================================================================
A token bucket controls the rate at which operations can proceed.
Tokens are added at a fixed rate; each operation consumes a token.

THE PATTERN:
- Bucket holds up to N tokens (max capacity)
- Tokens are added at rate R per second
- Each request consumes one token
- If no tokens available, request waits or fails

USE CASES:
- API rate limiting
- Network bandwidth control
- Request throttling
- Resource access control

API COVERED:
- sync.Mutex - Bucket state protection
- sync.Cond - Waiting for tokens
- Time-based token refill
- Try-acquire semantics
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

// ============================================================================
// TOKEN BUCKET IMPLEMENTATION
// ============================================================================

Token_Bucket :: struct {
    tokens: f64,           // Current number of tokens
    max_tokens: f64,       // Maximum bucket capacity
    refill_rate: f64,      // Tokens per second
    last_refill: time.Time,
    
    mutex: sync.Mutex,
    has_tokens: sync.Cond,
    
    // Statistics
    requests_allowed: int,
    requests_denied: int,
}

// Initialize the bucket
bucket_init :: proc(b: ^Token_Bucket, max_tokens: f64, refill_rate: f64) {
    b.tokens = max_tokens  // Start full
    b.max_tokens = max_tokens
    b.refill_rate = refill_rate
    b.last_refill = time.now()
}

// Refill tokens based on elapsed time (must hold mutex)
bucket_refill :: proc(b: ^Token_Bucket) {
    now := time.now()
    elapsed := time.duration_seconds(time.diff(b.last_refill, now))
    
    if elapsed > 0 {
        new_tokens := elapsed * b.refill_rate
        b.tokens = min(b.tokens + new_tokens, b.max_tokens)
        b.last_refill = now
    }
}

// Acquire a token (blocking)
bucket_acquire :: proc(b: ^Token_Bucket) {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    
    for {
        bucket_refill(b)
        
        if b.tokens >= 1.0 {
            b.tokens -= 1.0
            b.requests_allowed += 1
            return
        }
        
        // Wait for tokens (check every 10ms)
        sync.mutex_unlock(&b.mutex)
        time.sleep(10 * time.Millisecond)
        sync.mutex_lock(&b.mutex)
    }
}

// Try to acquire a token (non-blocking)
bucket_try_acquire :: proc(b: ^Token_Bucket) -> bool {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    
    bucket_refill(b)
    
    if b.tokens >= 1.0 {
        b.tokens -= 1.0
        b.requests_allowed += 1
        return true
    }
    
    b.requests_denied += 1
    return false
}

// Acquire multiple tokens (blocking)
bucket_acquire_n :: proc(b: ^Token_Bucket, n: f64) {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    
    for {
        bucket_refill(b)
        
        if b.tokens >= n {
            b.tokens -= n
            b.requests_allowed += 1
            return
        }
        
        sync.mutex_unlock(&b.mutex)
        time.sleep(10 * time.Millisecond)
        sync.mutex_lock(&b.mutex)
    }
}

// Get current token count
bucket_tokens :: proc(b: ^Token_Bucket) -> f64 {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    bucket_refill(b)
    return b.tokens
}

// ============================================================================
// WORKER THREADS
// ============================================================================

Worker_Data :: struct {
    bucket: ^Token_Bucket,
    id: int,
    requests: int,
    completed: ^int,
    mutex: ^sync.Mutex,
}

// Worker that uses blocking acquire
blocking_worker :: proc(t: ^thread.Thread) {
    data := cast(^Worker_Data)t.data
    
    for i in 0..<data.requests {
        bucket_acquire(data.bucket)
        
        fmt.printf("[Worker %d] Request %d allowed\n", data.id, i + 1)
        
        sync.mutex_lock(data.mutex)
        data.completed^ += 1
        sync.mutex_unlock(data.mutex)
        
        // Simulate request processing
        time.sleep(5 * time.Millisecond)
    }
}

// Worker that uses non-blocking try_acquire
nonblocking_worker :: proc(t: ^thread.Thread) {
    data := cast(^Worker_Data)t.data
    
    successful := 0
    attempts := 0
    
    for successful < data.requests && attempts < data.requests * 10 {
        if bucket_try_acquire(data.bucket) {
            successful += 1
            
            sync.mutex_lock(data.mutex)
            data.completed^ += 1
            sync.mutex_unlock(data.mutex)
        }
        
        attempts += 1
        time.sleep(5 * time.Millisecond)
    }
    
    fmt.printf("[Worker %d] Completed %d/%d requests in %d attempts\n",
               data.id, successful, data.requests, attempts)
}

// ============================================================================
// MAIN - Test token bucket
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 44: Token Bucket Rate Limiter")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Basic Rate Limiting ---")
    fmt.println()
    fmt.println("Bucket: 5 tokens max, 10 tokens/second refill")
    fmt.println()
    
    {
        bucket: Token_Bucket
        bucket_init(&bucket, 5.0, 10.0)
        
        // Burst: consume all 5 tokens quickly
        start := time.now()
        for i in 0..<5 {
            if bucket_try_acquire(&bucket) {
                fmt.printf("Token %d acquired\n", i + 1)
            }
        }
        burst_time := time.duration_milliseconds(time.since(start))
        
        // Next should fail (no tokens)
        immediate := bucket_try_acquire(&bucket)
        fmt.printf("Immediate after burst: %v\n", immediate)
        
        // Wait for refill
        time.sleep(200 * time.Millisecond)  // Should get ~2 tokens
        tokens_after := bucket_tokens(&bucket)
        fmt.printf("Tokens after 200ms: %.1f\n", tokens_after)
        
        if !immediate && tokens_after >= 1.5 && burst_time < 50 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 2: Blocking Workers ---")
    fmt.println()
    fmt.println("3 workers, each making 3 requests (9 total)")
    fmt.println("Bucket: 3 tokens max, 20 tokens/second")
    fmt.println()
    
    {
        bucket: Token_Bucket
        bucket_init(&bucket, 3.0, 20.0)
        
        completed := 0
        completed_mutex: sync.Mutex
        
        workers: [3]^thread.Thread
        datas: [3]Worker_Data
        
        for i in 0..<3 {
            datas[i] = Worker_Data{
                bucket = &bucket,
                id = i + 1,
                requests = 3,
                completed = &completed,
                mutex = &completed_mutex,
            }
            workers[i] = thread.create(blocking_worker)
            workers[i].data = &datas[i]
        }
        
        start := time.now()
        
        for w in workers {
            thread.start(w)
        }
        
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        
        elapsed := time.duration_milliseconds(time.since(start))
        
        fmt.println()
        fmt.printf("Completed: %d requests\n", completed)
        fmt.printf("Time: %d ms\n", int(elapsed))
        fmt.printf("Allowed: %d, Denied: %d\n", 
                   bucket.requests_allowed, bucket.requests_denied)
        
        if completed == 9 {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 3: Non-Blocking with Retries ---")
    fmt.println()
    
    {
        bucket: Token_Bucket
        bucket_init(&bucket, 2.0, 5.0)  // Slow refill
        
        completed := 0
        completed_mutex: sync.Mutex
        
        workers: [2]^thread.Thread
        datas: [2]Worker_Data
        
        for i in 0..<2 {
            datas[i] = Worker_Data{
                bucket = &bucket,
                id = i + 1,
                requests = 3,
                completed = &completed,
                mutex = &completed_mutex,
            }
            workers[i] = thread.create(nonblocking_worker)
            workers[i].data = &datas[i]
        }
        
        for w in workers {
            thread.start(w)
        }
        
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        
        fmt.println()
        fmt.printf("Total completed: %d\n", completed)
        fmt.printf("Allowed: %d, Denied: %d\n",
                   bucket.requests_allowed, bucket.requests_denied)
        
        // With slow refill, we expect some denials but some completions
        if bucket.requests_denied > 0 && completed >= 2 {
            fmt.println("✓ Test 3 PASSED - Rate limiting working!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Token Bucket Pattern ---")
    fmt.println()
    fmt.println("Parameters:")
    fmt.println("  - max_tokens: Burst capacity")
    fmt.println("  - refill_rate: Sustainable rate (tokens/sec)")
    fmt.println()
    fmt.println("Operations:")
    fmt.println("  - acquire(): Block until token available")
    fmt.println("  - try_acquire(): Return immediately")
    fmt.println("  - acquire_n(n): Acquire multiple tokens")
    fmt.println()
    fmt.println("Properties:")
    fmt.println("  - Allows bursts up to max_tokens")
    fmt.println("  - Enforces average rate = refill_rate")
    fmt.println("  - Simple and efficient")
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
    fmt.println("Example 44 completed!")
}
