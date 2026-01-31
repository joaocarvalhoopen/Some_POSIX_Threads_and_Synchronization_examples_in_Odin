/*
    Example 13: Read-Write Mutex - Multiple Readers, Single Writer
    ================================================================
    
    This example demonstrates sync.RW_Mutex, which allows multiple concurrent
    readers OR a single exclusive writer.
    
    KEY CONCEPTS:
    -------------
    1. sync.RW_Mutex - Read-write mutex
    2. Shared (read) locks - Multiple readers can hold simultaneously
    3. Exclusive (write) locks - Only one writer, no readers
    4. When to use RW_Mutex vs regular Mutex
    
    THE PATTERN:
    ------------
    - READ (Shared): Multiple threads can read simultaneously
    - WRITE (Exclusive): Only one thread can write, blocks all readers
    
    USE CASES:
    ----------
    - Caches: Many reads, occasional writes
    - Configuration data: Rarely changes, frequently read
    - Shared data structures: Read-heavy workloads
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// SHARED DATA
// ============================================================================
Shared_Config :: struct {
    version:    int,
    value:      int,
    read_count: int,
    rw_mutex:   sync.RW_Mutex,
}

// ============================================================================
// READER PROCEDURE
// ============================================================================
// Multiple readers can execute this concurrently
reader_proc :: proc(t: ^thread.Thread) {
    config := cast(^Shared_Config)t.data
    reader_id := t.user_index
    
    for _ in 0..<10 {
        // Acquire SHARED (read) lock
        sync.rw_mutex_shared_lock(&config.rw_mutex)
        
        // Multiple threads can be here simultaneously!
        current_version := config.version
        current_value := config.value
        sync.atomic_add(&config.read_count, 1)
        
        // Simulate reading time
        time.sleep(1 * time.Millisecond)
        
        sync.rw_mutex_shared_unlock(&config.rw_mutex)
        
        time.sleep(5 * time.Millisecond)
    }
}

// ============================================================================
// WRITER PROCEDURE
// ============================================================================
// Only one writer at a time, and no readers while writing
writer_proc :: proc(t: ^thread.Thread) {
    config := cast(^Shared_Config)t.data
    writer_id := t.user_index
    
    for i in 0..<5 {
        // Acquire EXCLUSIVE (write) lock
        sync.rw_mutex_lock(&config.rw_mutex)
        
        // Only THIS thread can be here - no other readers or writers
        config.version += 1
        config.value = i * 100
        
        fmt.printf("[Writer %d] Updated: version=%d, value=%d\n",
                   writer_id, config.version, config.value)
        
        // Simulate writing time
        time.sleep(10 * time.Millisecond)
        
        sync.rw_mutex_unlock(&config.rw_mutex)
        
        time.sleep(20 * time.Millisecond)
    }
}

// ============================================================================
// GUARD VERSIONS
// ============================================================================
// Using guards for automatic unlocking
read_value_safe :: proc(config: ^Shared_Config) -> (int, int) {
    if sync.rw_mutex_shared_guard(&config.rw_mutex) {
        return config.version, config.value
    }
    return 0, 0  // Unreachable
}

write_value_safe :: proc(config: ^Shared_Config, new_value: int) {
    if sync.rw_mutex_guard(&config.rw_mutex) {
        config.version += 1
        config.value = new_value
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 13: Read-Write Mutex - Multiple Readers, Single Writer")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Concurrent readers, single writer
    // ========================================================================
    fmt.println("--- Test 1: Concurrent Readers with Writer ---")
    fmt.println()
    
    {
        config := Shared_Config{
            version    = 0,
            value      = 0,
            read_count = 0,
        }
        
        // Create 4 readers and 1 writer
        readers: [4]^thread.Thread
        writer: ^thread.Thread
        
        for i in 0..<4 {
            readers[i] = thread.create(reader_proc)
            readers[i].data = &config
            readers[i].user_index = i + 1
        }
        
        writer = thread.create(writer_proc)
        writer.data = &config
        writer.user_index = 1
        
        // Start all threads
        for r in readers do thread.start(r)
        thread.start(writer)
        
        // Wait for completion
        for r in readers {
            thread.join(r)
            thread.destroy(r)
        }
        thread.join(writer)
        thread.destroy(writer)
        
        fmt.printf("\nFinal state: version=%d, value=%d\n", 
                   config.version, config.value)
        fmt.printf("Total reads: %d\n", config.read_count)
        
        // Writer did 5 updates, so version should be 5
        if config.version == 5 && config.read_count > 0 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Guard versions
    // ========================================================================
    fmt.println("--- Test 2: Using RW_Mutex Guards ---")
    fmt.println()
    
    {
        config := Shared_Config{version = 0, value = 100}
        
        // Read initial value
        v1, val1 := read_value_safe(&config)
        fmt.printf("Read: version=%d, value=%d\n", v1, val1)
        
        // Write new value
        write_value_safe(&config, 200)
        fmt.println("Write: set value=200")
        
        // Read updated value
        v2, val2 := read_value_safe(&config)
        fmt.printf("Read: version=%d, value=%d\n", v2, val2)
        
        if v2 == 1 && val2 == 200 {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TRY_LOCK VARIANTS
    // ========================================================================
    fmt.println("--- RW_Mutex Try Lock Variants ---")
    fmt.println()
    
    {
        rw: sync.RW_Mutex
        
        // Try exclusive lock
        if sync.rw_mutex_try_lock(&rw) {
            fmt.println("Got exclusive lock with try_lock")
            sync.rw_mutex_unlock(&rw)
        }
        
        // Get shared lock
        sync.rw_mutex_shared_lock(&rw)
        fmt.println("Holding shared lock...")
        
        // Try exclusive while holding shared - should fail
        if sync.rw_mutex_try_lock(&rw) {
            fmt.println("Got exclusive lock (unexpected!)")
            sync.rw_mutex_unlock(&rw)
        } else {
            fmt.println("Cannot get exclusive lock while shared lock held ✓")
        }
        
        // Another shared lock should succeed
        if sync.rw_mutex_try_shared_lock(&rw) {
            fmt.println("Got another shared lock ✓")
            sync.rw_mutex_shared_unlock(&rw)
        }
        
        sync.rw_mutex_shared_unlock(&rw)
    }
    fmt.println()
    
    // ========================================================================
    // WHEN TO USE RW_MUTEX
    // ========================================================================
    fmt.println("--- When to Use RW_Mutex vs Mutex ---")
    fmt.println()
    fmt.println("Use RW_Mutex when:")
    fmt.println("  - Reads are much more frequent than writes")
    fmt.println("  - Read operations are relatively slow")
    fmt.println("  - You want to maximize read concurrency")
    fmt.println()
    fmt.println("Use regular Mutex when:")
    fmt.println("  - Writes are frequent")
    fmt.println("  - Operations are very quick")
    fmt.println("  - Simpler code is preferred")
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
    fmt.println("Example 13 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 13: Read-Write Mutex - Multiple Readers, Single Writer
    ============================================================
    
    --- Test 1: Concurrent Readers with Writer ---
    
    [Writer 1] Updated: version=1, value=0
    [Writer 1] Updated: version=2, value=100
    ...
    
    Final state: version=5, value=400
    Total reads: 40
    ✓ Test 1 PASSED
    
    --- Test 2: Using RW_Mutex Guards ---
    
    Read: version=0, value=100
    Write: set value=200
    Read: version=1, value=200
    ✓ Test 2 PASSED
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 2/2
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. RW_Mutex allows multiple concurrent readers
    2. Writers get exclusive access (no readers, no other writers)
    3. rw_mutex_shared_lock() for read access
    4. rw_mutex_lock() for write access
    5. Use guards for automatic unlocking
    6. Best for read-heavy workloads with occasional writes
*/
