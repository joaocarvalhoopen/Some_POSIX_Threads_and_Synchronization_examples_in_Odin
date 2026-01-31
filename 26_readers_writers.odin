/*
    Example 26: Readers-Writers Problem
    ====================================
    
    This classic problem involves a shared resource that can be read
    by multiple threads simultaneously OR written by one thread exclusively.
    
    THE PROBLEM:
    ------------
    - Multiple readers can read simultaneously (no conflict)
    - Writers need exclusive access
    - Writers block readers, readers block writers
    
    VARIANTS:
    ---------
    1. Readers preference: Readers can starve writers
    2. Writers preference: Writers can starve readers
    3. Fair: FIFO ordering (demonstrated here)
    
    ODIN SOLUTION:
    --------------
    Odin's sync.RW_Mutex implements a fair solution
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// SHARED DATABASE
// ============================================================================
Database :: struct {
    data:           int,
    mutex:          sync.RW_Mutex,
    read_count:     int,
    write_count:    int,
    stats_mutex:    sync.Mutex,
}

db_read :: proc(db: ^Database, reader_id: int) -> int {
    // Acquire read lock
    sync.shared_lock(&db.mutex)
    defer sync.shared_unlock(&db.mutex)
    
    // Multiple readers can be here simultaneously
    sync.mutex_lock(&db.stats_mutex)
    db.read_count += 1
    sync.mutex_unlock(&db.stats_mutex)
    
    // Simulate reading
    time.sleep(20 * time.Millisecond)
    value := db.data
    
    return value
}

db_write :: proc(db: ^Database, writer_id: int, value: int) {
    // Acquire write lock (exclusive)
    sync.lock(&db.mutex)
    defer sync.unlock(&db.mutex)
    
    // Only one writer can be here
    sync.mutex_lock(&db.stats_mutex)
    db.write_count += 1
    sync.mutex_unlock(&db.stats_mutex)
    
    // Simulate writing
    time.sleep(30 * time.Millisecond)
    db.data = value
}

// ============================================================================
// READER THREAD
// ============================================================================
Reader_Data :: struct {
    db:        ^Database,
    id:        int,
    reads:     int,
    sum:       int,  // Sum of all values read
}

reader_proc :: proc(t: ^thread.Thread) {
    data := cast(^Reader_Data)t.data
    
    for i in 1..=data.reads {
        value := db_read(data.db, data.id)
        data.sum += value
        fmt.printf("[Reader %d] Read #%d: value = %d\n", data.id, i, value)
        time.sleep(10 * time.Millisecond)
    }
}

// ============================================================================
// WRITER THREAD
// ============================================================================
Writer_Data :: struct {
    db:     ^Database,
    id:     int,
    writes: int,
}

writer_proc :: proc(t: ^thread.Thread) {
    data := cast(^Writer_Data)t.data
    
    for i in 1..=data.writes {
        new_value := data.id * 100 + i
        db_write(data.db, data.id, new_value)
        fmt.printf("[Writer %d] Write #%d: set value = %d\n",
                   data.id, i, new_value)
        time.sleep(40 * time.Millisecond)
    }
}

// ============================================================================
// CUSTOM RW LOCK (for educational purposes)
// ============================================================================
Custom_RW_Lock :: struct {
    mutex:          sync.Mutex,
    cond:           sync.Cond,
    readers:        int,
    writer_active:  bool,
    writers_waiting: int,
}

rw_lock_read_lock :: proc(lock: ^Custom_RW_Lock) {
    sync.mutex_lock(&lock.mutex)
    defer sync.mutex_unlock(&lock.mutex)
    
    // Wait while writer is active or writers are waiting (writer preference)
    for lock.writer_active || lock.writers_waiting > 0 {
        sync.cond_wait(&lock.cond, &lock.mutex)
    }
    lock.readers += 1
}

rw_lock_read_unlock :: proc(lock: ^Custom_RW_Lock) {
    sync.mutex_lock(&lock.mutex)
    lock.readers -= 1
    if lock.readers == 0 {
        sync.cond_broadcast(&lock.cond)
    }
    sync.mutex_unlock(&lock.mutex)
}

rw_lock_write_lock :: proc(lock: ^Custom_RW_Lock) {
    sync.mutex_lock(&lock.mutex)
    defer sync.mutex_unlock(&lock.mutex)
    
    lock.writers_waiting += 1
    for lock.readers > 0 || lock.writer_active {
        sync.cond_wait(&lock.cond, &lock.mutex)
    }
    lock.writers_waiting -= 1
    lock.writer_active = true
}

rw_lock_write_unlock :: proc(lock: ^Custom_RW_Lock) {
    sync.mutex_lock(&lock.mutex)
    lock.writer_active = false
    sync.cond_broadcast(&lock.cond)
    sync.mutex_unlock(&lock.mutex)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 26: Readers-Writers Problem")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Using Odin's RW_Mutex
    // ========================================================================
    fmt.println("--- Test 1: Multiple Readers, Single Writer ---")
    fmt.println()
    
    {
        db: Database
        db.data = 0
        
        NUM_READERS :: 3
        NUM_WRITERS :: 2
        READS_PER_READER :: 3
        WRITES_PER_WRITER :: 2
        
        reader_data: [NUM_READERS]Reader_Data
        writer_data: [NUM_WRITERS]Writer_Data
        reader_threads: [NUM_READERS]^thread.Thread
        writer_threads: [NUM_WRITERS]^thread.Thread
        
        // Initialize readers
        for i in 0..<NUM_READERS {
            reader_data[i] = Reader_Data{
                db    = &db,
                id    = i + 1,
                reads = READS_PER_READER,
            }
            reader_threads[i] = thread.create(reader_proc)
            reader_threads[i].data = &reader_data[i]
        }
        
        // Initialize writers
        for i in 0..<NUM_WRITERS {
            writer_data[i] = Writer_Data{
                db     = &db,
                id     = i + 1,
                writes = WRITES_PER_WRITER,
            }
            writer_threads[i] = thread.create(writer_proc)
            writer_threads[i].data = &writer_data[i]
        }
        
        // Start all threads
        for t in reader_threads do thread.start(t)
        for t in writer_threads do thread.start(t)
        
        // Wait for completion
        for t in reader_threads {
            thread.join(t)
            thread.destroy(t)
        }
        for t in writer_threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        expected_reads := NUM_READERS * READS_PER_READER
        expected_writes := NUM_WRITERS * WRITES_PER_WRITER
        
        fmt.printf("\nTotal reads: %d (expected: %d)\n", db.read_count, expected_reads)
        fmt.printf("Total writes: %d (expected: %d)\n", db.write_count, expected_writes)
        
        if db.read_count == expected_reads && db.write_count == expected_writes {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Concurrent reads verification
    // ========================================================================
    fmt.println("--- Test 2: Verify Concurrent Reads ---")
    fmt.println()
    
    {
        Concurrent_Data :: struct {
            mutex:       sync.RW_Mutex,
            max_readers: int,
            current:     int,
            lock:        sync.Mutex,
        }
        
        concurrent_read :: proc(t: ^thread.Thread) {
            data := cast(^Concurrent_Data)t.data
            
            sync.shared_lock(&data.mutex)
            
            sync.mutex_lock(&data.lock)
            data.current += 1
            if data.current > data.max_readers {
                data.max_readers = data.current
            }
            current := data.current
            sync.mutex_unlock(&data.lock)
            
            fmt.printf("Reader active (concurrent readers: %d)\n", current)
            time.sleep(50 * time.Millisecond)
            
            sync.mutex_lock(&data.lock)
            data.current -= 1
            sync.mutex_unlock(&data.lock)
            
            sync.shared_unlock(&data.mutex)
        }
        
        data: Concurrent_Data
        threads: [5]^thread.Thread
        
        for i in 0..<5 {
            threads[i] = thread.create(concurrent_read)
            threads[i].data = &data
            thread.start(threads[i])
        }
        
        // Give threads time to start concurrently
        time.sleep(20 * time.Millisecond)
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("\nMax concurrent readers: %d\n", data.max_readers)
        
        // Should have more than 1 concurrent reader
        if data.max_readers > 1 {
            fmt.println("✓ Test 2 PASSED - Multiple readers ran concurrently!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED - Readers didn't run concurrently")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Readers-Writers Pattern ---")
    fmt.println()
    fmt.println("Using sync.RW_Mutex:")
    fmt.println()
    fmt.println("For reading:")
    fmt.println("  sync.shared_lock(&mutex)    // Acquire read lock")
    fmt.println("  defer sync.shared_unlock(&mutex)")
    fmt.println("  // Read data (multiple readers OK)")
    fmt.println()
    fmt.println("For writing:")
    fmt.println("  sync.lock(&mutex)           // Acquire write lock")
    fmt.println("  defer sync.unlock(&mutex)")
    fmt.println("  // Write data (exclusive access)")
    fmt.println()
    fmt.println("Properties:")
    fmt.println("  - Multiple readers: allowed")
    fmt.println("  - Single writer: exclusive")
    fmt.println("  - Reader + writer: blocked")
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
    fmt.println("Example 26 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. RW_Mutex allows multiple readers OR single writer
    2. shared_lock/shared_unlock for readers
    3. lock/unlock for writers
    4. Use when reads vastly outnumber writes
    5. Writers get exclusive access
    6. Odin's implementation is fair (no starvation)
*/
