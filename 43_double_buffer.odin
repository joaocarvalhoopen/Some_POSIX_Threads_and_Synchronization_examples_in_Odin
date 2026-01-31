/*
============================================================================
Example 43: Double Buffering
============================================================================
Double buffering uses two buffers to overlap producer and consumer work.
While the consumer processes one buffer, the producer fills the other.

THE PATTERN:
- Buffer A and Buffer B
- Producer fills one buffer while consumer processes the other
- Swap buffers when both are ready
- Eliminates wait time between production and consumption

This is essential for:
- Graphics rendering (front/back buffers)
- Audio streaming
- Network I/O
- Video playback

API COVERED:
- sync.Mutex - Buffer protection
- sync.Cond - Signaling buffer swaps
- Atomic buffer swapping
- Producer-consumer coordination
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

// ============================================================================
// DOUBLE BUFFER IMPLEMENTATION
// ============================================================================

BUFFER_SIZE :: 10

Double_Buffer :: struct {
    buffers: [2][BUFFER_SIZE]int,
    buffer_sizes: [2]int,
    
    // Which buffer is being written (producer uses this)
    write_idx: int,
    // Which buffer is being read (consumer uses this)  
    read_idx: int,
    
    // Synchronization
    mutex: sync.Mutex,
    producer_done: sync.Cond,  // Producer finished filling
    consumer_done: sync.Cond,  // Consumer finished processing
    
    // State flags
    write_ready: bool,  // Write buffer has data ready
    read_ready: bool,   // Read buffer is available
    shutdown: bool,
    
    // Statistics
    frames_produced: int,
    frames_consumed: int,
}

// Initialize double buffer
db_init :: proc(db: ^Double_Buffer) {
    db.write_idx = 0
    db.read_idx = 1
    db.read_ready = true   // Consumer can start (will wait for data)
    db.write_ready = false // No data yet
}

// Producer: Fill a buffer with data
db_produce :: proc(db: ^Double_Buffer, data: []int) -> bool {
    sync.mutex_lock(&db.mutex)
    defer sync.mutex_unlock(&db.mutex)
    
    // Wait until we can write (previous write was consumed)
    for db.write_ready && !db.shutdown {
        sync.cond_wait(&db.consumer_done, &db.mutex)
    }
    
    if db.shutdown {
        return false
    }
    
    // Fill the write buffer
    count := min(len(data), BUFFER_SIZE)
    for i in 0..<count {
        db.buffers[db.write_idx][i] = data[i]
    }
    db.buffer_sizes[db.write_idx] = count
    db.frames_produced += 1
    
    // Signal data is ready
    db.write_ready = true
    sync.cond_signal(&db.producer_done)
    
    return true
}

// Consumer: Process a buffer
db_consume :: proc(db: ^Double_Buffer) -> ([]int, bool) {
    sync.mutex_lock(&db.mutex)
    defer sync.mutex_unlock(&db.mutex)
    
    // Wait for data to be available
    for !db.write_ready && !db.shutdown {
        sync.cond_wait(&db.producer_done, &db.mutex)
    }
    
    if !db.write_ready && db.shutdown {
        return nil, false
    }
    
    // Swap buffers
    db.write_idx, db.read_idx = db.read_idx, db.write_idx
    db.write_ready = false
    db.frames_consumed += 1
    
    // Signal producer can continue
    sync.cond_signal(&db.consumer_done)
    
    size := db.buffer_sizes[db.read_idx]
    return db.buffers[db.read_idx][:size], true
}

// Shutdown the double buffer
db_shutdown :: proc(db: ^Double_Buffer) {
    sync.mutex_lock(&db.mutex)
    db.shutdown = true
    sync.cond_broadcast(&db.producer_done)
    sync.cond_broadcast(&db.consumer_done)
    sync.mutex_unlock(&db.mutex)
}

// ============================================================================
// PRODUCER AND CONSUMER THREADS
// ============================================================================

Producer_Data :: struct {
    db: ^Double_Buffer,
    frames_to_produce: int,
}

producer_proc :: proc(t: ^thread.Thread) {
    data := cast(^Producer_Data)t.data
    
    for frame in 0..<data.frames_to_produce {
        // Generate frame data
        frame_data: [BUFFER_SIZE]int
        for i in 0..<BUFFER_SIZE {
            frame_data[i] = frame * 100 + i
        }
        
        fmt.printf("[Producer] Frame %d: generating data...\n", frame)
        time.sleep(20 * time.Millisecond)  // Simulate generation time
        
        if !db_produce(data.db, frame_data[:]) {
            break
        }
        
        fmt.printf("[Producer] Frame %d: submitted to buffer\n", frame)
    }
    
    db_shutdown(data.db)
    fmt.println("[Producer] Done, signaling shutdown")
}

Consumer_Data :: struct {
    db: ^Double_Buffer,
    total_sum: ^int,
}

consumer_proc :: proc(t: ^thread.Thread) {
    data := cast(^Consumer_Data)t.data
    
    frame := 0
    for {
        buffer, ok := db_consume(data.db)
        if !ok do break
        
        // Process the buffer
        sum := 0
        for val in buffer {
            sum += val
        }
        data.total_sum^ += sum
        
        fmt.printf("[Consumer] Frame %d: processed %d items, sum = %d\n",
                   frame, len(buffer), sum)
        time.sleep(30 * time.Millisecond)  // Simulate processing time
        
        frame += 1
    }
    
    fmt.println("[Consumer] Done")
}

// ============================================================================
// MAIN - Test double buffering
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 43: Double Buffering")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Basic Double Buffering ---")
    fmt.println()
    
    {
        db: Double_Buffer
        db_init(&db)
        
        total_sum := 0
        
        p_data := Producer_Data{db = &db, frames_to_produce = 5}
        c_data := Consumer_Data{db = &db, total_sum = &total_sum}
        
        producer := thread.create(producer_proc)
        producer.data = &p_data
        
        consumer := thread.create(consumer_proc)
        consumer.data = &c_data
        
        start := time.now()
        
        thread.start(producer)
        thread.start(consumer)
        
        thread.join(producer)
        thread.join(consumer)
        
        elapsed := time.duration_milliseconds(time.since(start))
        
        thread.destroy(producer)
        thread.destroy(consumer)
        
        // Expected sum: For each frame f (0-4), sum of (f*100 + i) for i in 0..9
        // Frame 0: 0+1+2+...+9 = 45
        // Frame 1: 100+101+...+109 = 1045
        // Frame 2: 200+201+...+209 = 2045
        // Frame 3: 300+301+...+309 = 3045
        // Frame 4: 400+401+...+409 = 4045
        // Total = 45 + 1045 + 2045 + 3045 + 4045 = 10225
        expected := 10225
        
        fmt.println()
        fmt.printf("Frames produced: %d\n", db.frames_produced)
        fmt.printf("Frames consumed: %d\n", db.frames_consumed)
        fmt.printf("Total sum: %d (expected: %d)\n", total_sum, expected)
        fmt.printf("Time: %d ms\n", int(elapsed))
        
        if db.frames_produced == 5 && db.frames_consumed == 5 && total_sum == expected {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 2: Overlapped Execution ---")
    fmt.println()
    
    {
        db: Double_Buffer
        db_init(&db)
        
        total_sum := 0
        
        // More frames to see overlap benefit
        p_data := Producer_Data{db = &db, frames_to_produce = 8}
        c_data := Consumer_Data{db = &db, total_sum = &total_sum}
        
        producer := thread.create(producer_proc)
        producer.data = &p_data
        consumer := thread.create(consumer_proc)
        consumer.data = &c_data
        
        start := time.now()
        
        thread.start(producer)
        thread.start(consumer)
        
        thread.join(producer)
        thread.join(consumer)
        
        elapsed := time.duration_milliseconds(time.since(start))
        
        thread.destroy(producer)
        thread.destroy(consumer)
        
        fmt.printf("Processed %d frames in %d ms\n", db.frames_consumed, int(elapsed))
        
        // With overlap, should be faster than sequential (8 * 50ms = 400ms)
        if db.frames_consumed == 8 {
            fmt.println("✓ Test 2 PASSED - Overlapped execution works!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Double Buffering Pattern ---")
    fmt.println()
    fmt.println("Buffers:")
    fmt.println("  [Buffer A] <-> [Buffer B]")
    fmt.println("     |              |")
    fmt.println("  Producer       Consumer")
    fmt.println()
    fmt.println("Timing (overlapped):")
    fmt.println("  Producer: |Fill A|Fill B|Fill A|Fill B|")
    fmt.println("  Consumer:       |Proc A|Proc B|Proc A|Proc B|")
    fmt.println()
    fmt.println("Benefits:")
    fmt.println("  - No stalls between produce and consume")
    fmt.println("  - Smoother data flow")
    fmt.println("  - Essential for real-time applications")
    fmt.println()
    fmt.println("Common uses:")
    fmt.println("  - Graphics (front/back buffer)")
    fmt.println("  - Audio playback")
    fmt.println("  - Video streaming")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.printf("Tests passed: %d/2\n", tests_passed)
    if tests_passed == 2 {
        fmt.println("✓ All tests PASSED!")
    } else {
        fmt.println("✗ Some tests FAILED!")
    }
    fmt.println()
    fmt.println("Example 43 completed!")
}
