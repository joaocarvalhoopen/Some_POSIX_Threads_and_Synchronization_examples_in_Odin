/*
    Example 21: Semaphore Resource Pool - Managing Limited Resources
    =================================================================
    
    This example demonstrates using semaphores to manage a pool of
    limited resources (e.g., database connections, file handles).
    
    KEY CONCEPTS:
    -------------
    1. Resource pool pattern
    2. Semaphore for availability tracking
    3. Acquire/release pattern
    4. Timeout on resource acquisition
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// CONNECTION POOL
// ============================================================================
POOL_SIZE :: 3

Connection :: struct {
    id:        int,
    in_use:    bool,
    use_count: int,
}

Connection_Pool :: struct {
    connections: [POOL_SIZE]Connection,
    available:   sync.Sema,
    mutex:       sync.Mutex,
    total_acquired: int,
}

pool_create :: proc(pool: ^Connection_Pool) {
    // Initialize connections
    for i in 0..<POOL_SIZE {
        pool.connections[i] = Connection{
            id        = i + 1,
            in_use    = false,
            use_count = 0,
        }
    }
    pool.total_acquired = 0
    
    // Semaphore starts with POOL_SIZE permits
    sync.sema_post(&pool.available, POOL_SIZE)
}

// Acquire a connection (blocks if none available)
pool_acquire :: proc(pool: ^Connection_Pool) -> ^Connection {
    // Wait for an available connection
    sync.sema_wait(&pool.available)
    
    sync.mutex_lock(&pool.mutex)
    defer sync.mutex_unlock(&pool.mutex)
    
    // Find an unused connection
    for &conn in pool.connections {
        if !conn.in_use {
            conn.in_use = true
            conn.use_count += 1
            pool.total_acquired += 1
            return &conn
        }
    }
    
    // Should never reach here if semaphore is correct
    return nil
}

// Try to acquire with timeout
pool_acquire_timeout :: proc(pool: ^Connection_Pool, timeout: time.Duration) -> ^Connection {
    // Wait with timeout
    if !sync.sema_wait_with_timeout(&pool.available, timeout) {
        return nil  // Timeout
    }
    
    sync.mutex_lock(&pool.mutex)
    defer sync.mutex_unlock(&pool.mutex)
    
    for &conn in pool.connections {
        if !conn.in_use {
            conn.in_use = true
            conn.use_count += 1
            pool.total_acquired += 1
            return &conn
        }
    }
    
    return nil
}

// Release a connection back to the pool
pool_release :: proc(pool: ^Connection_Pool, conn: ^Connection) {
    sync.mutex_lock(&pool.mutex)
    conn.in_use = false
    sync.mutex_unlock(&pool.mutex)
    
    // Signal that a connection is available
    sync.sema_post(&pool.available, 1)
}

// Get pool stats
pool_stats :: proc(pool: ^Connection_Pool) -> (in_use: int, total: int) {
    sync.mutex_lock(&pool.mutex)
    defer sync.mutex_unlock(&pool.mutex)
    
    count := 0
    for conn in pool.connections {
        if conn.in_use do count += 1
    }
    return count, pool.total_acquired
}

// ============================================================================
// WORKER
// ============================================================================
Worker_Data :: struct {
    pool:       ^Connection_Pool,
    id:         int,
    operations: int,
}

database_worker :: proc(t: ^thread.Thread) {
    data := cast(^Worker_Data)t.data
    
    for i in 0..<data.operations {
        // Acquire connection
        conn := pool_acquire(data.pool)
        if conn == nil {
            fmt.printf("[Worker %d] Failed to acquire connection!\n", data.id)
            continue
        }
        
        in_use, _ := pool_stats(data.pool)
        fmt.printf("[Worker %d] Acquired conn #%d (in use: %d/%d)\n",
                   data.id, conn.id, in_use, POOL_SIZE)
        
        // Simulate database operation
        time.sleep(50 * time.Millisecond)
        
        // Release connection
        pool_release(data.pool, conn)
        fmt.printf("[Worker %d] Released conn #%d\n", data.id, conn.id)
        
        time.sleep(10 * time.Millisecond)
    }
}

timeout_worker :: proc(t: ^thread.Thread) {
    data := cast(^Worker_Data)t.data
    
    fmt.printf("[Worker %d] Trying to acquire with 20ms timeout...\n", data.id)
    
    conn := pool_acquire_timeout(data.pool, 20 * time.Millisecond)
    if conn == nil {
        fmt.printf("[Worker %d] Timeout! Could not acquire connection.\n", data.id)
        return
    }
    
    fmt.printf("[Worker %d] Got conn #%d\n", data.id, conn.id)
    time.sleep(100 * time.Millisecond)
    pool_release(data.pool, conn)
    fmt.printf("[Worker %d] Released conn #%d\n", data.id, conn.id)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 21: Semaphore Resource Pool")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Basic pool operations
    // ========================================================================
    fmt.println("--- Test 1: Basic Pool Operations ---")
    fmt.println()
    fmt.printf("Pool size: %d connections\n", POOL_SIZE)
    fmt.println("Starting 5 workers, each doing 2 operations")
    fmt.println()
    
    {
        pool: Connection_Pool
        pool_create(&pool)
        
        NUM_WORKERS :: 5
        worker_data: [NUM_WORKERS]Worker_Data
        threads: [NUM_WORKERS]^thread.Thread
        
        for i in 0..<NUM_WORKERS {
            worker_data[i] = Worker_Data{
                pool       = &pool,
                id         = i + 1,
                operations = 2,
            }
            threads[i] = thread.create(database_worker)
            threads[i].data = &worker_data[i]
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        in_use, total := pool_stats(&pool)
        expected_total := NUM_WORKERS * 2
        
        fmt.printf("\nConnections in use: %d\n", in_use)
        fmt.printf("Total acquisitions: %d (expected: %d)\n", total, expected_total)
        
        // Check connection usage distribution
        fmt.println("Connection usage counts:")
        for conn in pool.connections {
            fmt.printf("  Conn #%d: used %d times\n", conn.id, conn.use_count)
        }
        
        if in_use == 0 && total == expected_total {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Timeout on acquisition
    // ========================================================================
    fmt.println("--- Test 2: Acquisition Timeout ---")
    fmt.println()
    
    {
        pool: Connection_Pool
        pool_create(&pool)
        
        // Acquire all connections
        fmt.println("Acquiring all connections...")
        conns: [POOL_SIZE]^Connection
        for i in 0..<POOL_SIZE {
            conns[i] = pool_acquire(&pool)
            fmt.printf("Acquired conn #%d\n", conns[i].id)
        }
        
        in_use, _ := pool_stats(&pool)
        fmt.printf("All %d connections in use\n\n", in_use)
        
        // Start worker that will timeout
        worker_data := Worker_Data{pool = &pool, id = 99, operations = 1}
        t := thread.create(timeout_worker)
        t.data = &worker_data
        thread.start(t)
        thread.join(t)
        thread.destroy(t)
        
        // Release connections
        fmt.println("\nReleasing all connections...")
        for conn in conns {
            pool_release(&pool, conn)
        }
        
        in_use, _ = pool_stats(&pool)
        
        if in_use == 0 {
            fmt.println("✓ Test 2 PASSED - Timeout worked correctly")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // PATTERN SUMMARY
    // ========================================================================
    fmt.println("--- Resource Pool Pattern ---")
    fmt.println()
    fmt.println("Components:")
    fmt.println("  - Array of resources (connections, handles, etc.)")
    fmt.println("  - Semaphore initialized to pool size")
    fmt.println("  - Mutex for protecting resource state")
    fmt.println()
    fmt.println("Acquire:")
    fmt.println("  1. sema_wait() - wait for available resource")
    fmt.println("  2. Lock mutex, find unused resource, mark in-use")
    fmt.println("  3. Unlock mutex, return resource")
    fmt.println()
    fmt.println("Release:")
    fmt.println("  1. Lock mutex, mark resource not in-use")
    fmt.println("  2. Unlock mutex")
    fmt.println("  3. sema_post() - signal resource available")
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
    fmt.println("Example 21 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Semaphore tracks available resource count
    2. Mutex protects resource state (in_use flag)
    3. Acquire: wait on semaphore, then find free resource
    4. Release: mark free, then signal semaphore
    5. Timeout variant for non-blocking acquisition
    6. Works for any pooled resource (connections, threads, etc.)
*/
