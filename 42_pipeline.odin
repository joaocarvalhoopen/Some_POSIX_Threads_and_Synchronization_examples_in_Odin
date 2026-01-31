/*
============================================================================
Example 42: Pipeline Pattern
============================================================================
A pipeline divides work into stages, where each stage runs in its own thread
and processes data as it flows through.

THE PATTERN:
- Stage 1: Generates or reads data
- Stage 2: Transforms data
- Stage 3: Processes or outputs data
- Data flows through bounded channels between stages

BENEFITS:
- Overlapped execution (all stages work simultaneously)
- Natural load balancing
- Easy to add/remove stages

This is common in data processing, video encoding, and stream processing.

API COVERED:
- sync.Mutex - Protecting queues
- sync.Cond - Signaling data availability
- Bounded channels (producer-consumer queues)
- Pipeline shutdown signaling
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

// ============================================================================
// BOUNDED CHANNEL (Queue between stages)
// ============================================================================

CHANNEL_SIZE :: 5

Channel :: struct {
    buffer: [CHANNEL_SIZE]int,
    head: int,
    tail: int,
    count: int,
    closed: bool,
    mutex: sync.Mutex,
    not_empty: sync.Cond,
    not_full: sync.Cond,
}

// Send a value (blocks if full, returns false if closed)
channel_send :: proc(ch: ^Channel, value: int) -> bool {
    sync.mutex_lock(&ch.mutex)
    defer sync.mutex_unlock(&ch.mutex)
    
    for ch.count == CHANNEL_SIZE && !ch.closed {
        sync.cond_wait(&ch.not_full, &ch.mutex)
    }
    
    if ch.closed {
        return false
    }
    
    ch.buffer[ch.tail] = value
    ch.tail = (ch.tail + 1) % CHANNEL_SIZE
    ch.count += 1
    
    sync.cond_signal(&ch.not_empty)
    return true
}

// Receive a value (blocks if empty, returns false if closed and empty)
channel_recv :: proc(ch: ^Channel) -> (int, bool) {
    sync.mutex_lock(&ch.mutex)
    defer sync.mutex_unlock(&ch.mutex)
    
    for ch.count == 0 && !ch.closed {
        sync.cond_wait(&ch.not_empty, &ch.mutex)
    }
    
    if ch.count == 0 {
        return 0, false
    }
    
    value := ch.buffer[ch.head]
    ch.head = (ch.head + 1) % CHANNEL_SIZE
    ch.count -= 1
    
    sync.cond_signal(&ch.not_full)
    return value, true
}

// Close the channel
channel_close :: proc(ch: ^Channel) {
    sync.mutex_lock(&ch.mutex)
    ch.closed = true
    sync.cond_broadcast(&ch.not_empty)
    sync.cond_broadcast(&ch.not_full)
    sync.mutex_unlock(&ch.mutex)
}

// ============================================================================
// PIPELINE STAGES
// ============================================================================

// Stage 1: Generate numbers
Stage1_Data :: struct {
    output: ^Channel,
    count: int,
}

stage1_generate :: proc(t: ^thread.Thread) {
    data := cast(^Stage1_Data)t.data
    
    for i in 1..=data.count {
        fmt.printf("[Stage 1] Generating: %d\n", i)
        channel_send(data.output, i)
        time.sleep(20 * time.Millisecond)  // Simulate work
    }
    
    channel_close(data.output)
    fmt.println("[Stage 1] Done, closing output")
}

// Stage 2: Square numbers
Stage2_Data :: struct {
    input: ^Channel,
    output: ^Channel,
}

stage2_square :: proc(t: ^thread.Thread) {
    data := cast(^Stage2_Data)t.data
    
    for {
        value, ok := channel_recv(data.input)
        if !ok do break
        
        squared := value * value
        fmt.printf("[Stage 2] %d -> %d\n", value, squared)
        channel_send(data.output, squared)
        time.sleep(30 * time.Millisecond)  // Simulate slower processing
    }
    
    channel_close(data.output)
    fmt.println("[Stage 2] Done, closing output")
}

// Stage 3: Accumulate results
Stage3_Data :: struct {
    input: ^Channel,
    total: ^int,
    count: ^int,
}

stage3_accumulate :: proc(t: ^thread.Thread) {
    data := cast(^Stage3_Data)t.data
    
    for {
        value, ok := channel_recv(data.input)
        if !ok do break
        
        data.total^ += value
        data.count^ += 1
        fmt.printf("[Stage 3] Accumulated: %d (total: %d)\n", value, data.total^)
        time.sleep(10 * time.Millisecond)  // Fast consumer
    }
    
    fmt.println("[Stage 3] Done")
}

// ============================================================================
// MAIN - Test pipeline
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 42: Pipeline Pattern")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Three-Stage Pipeline ---")
    fmt.println()
    fmt.println("Pipeline: Generate -> Square -> Accumulate")
    fmt.println()
    
    {
        // Channels between stages
        ch1: Channel  // Stage 1 -> Stage 2
        ch2: Channel  // Stage 2 -> Stage 3
        
        // Result accumulators
        total := 0
        count := 0
        
        // Stage data
        s1_data := Stage1_Data{output = &ch1, count = 5}
        s2_data := Stage2_Data{input = &ch1, output = &ch2}
        s3_data := Stage3_Data{input = &ch2, total = &total, count = &count}
        
        // Create threads
        t1 := thread.create(stage1_generate)
        t1.data = &s1_data
        
        t2 := thread.create(stage2_square)
        t2.data = &s2_data
        
        t3 := thread.create(stage3_accumulate)
        t3.data = &s3_data
        
        start := time.now()
        
        // Start pipeline
        thread.start(t1)
        thread.start(t2)
        thread.start(t3)
        
        // Wait for completion
        thread.join(t1)
        thread.join(t2)
        thread.join(t3)
        
        elapsed := time.duration_milliseconds(time.since(start))
        
        thread.destroy(t1)
        thread.destroy(t2)
        thread.destroy(t3)
        
        // Expected: 1^2 + 2^2 + 3^2 + 4^2 + 5^2 = 1 + 4 + 9 + 16 + 25 = 55
        expected := 55
        
        fmt.println()
        fmt.printf("Final total: %d (expected: %d)\n", total, expected)
        fmt.printf("Items processed: %d\n", count)
        fmt.printf("Pipeline time: %d ms\n", int(elapsed))
        
        if total == expected && count == 5 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 2: Pipeline Throughput ---")
    fmt.println()
    
    {
        ch1: Channel
        ch2: Channel
        
        total := 0
        count := 0
        
        s1_data := Stage1_Data{output = &ch1, count = 10}
        s2_data := Stage2_Data{input = &ch1, output = &ch2}
        s3_data := Stage3_Data{input = &ch2, total = &total, count = &count}
        
        t1 := thread.create(stage1_generate)
        t1.data = &s1_data
        t2 := thread.create(stage2_square)
        t2.data = &s2_data
        t3 := thread.create(stage3_accumulate)
        t3.data = &s3_data
        
        start := time.now()
        
        thread.start(t1)
        thread.start(t2)
        thread.start(t3)
        
        thread.join(t1)
        thread.join(t2)
        thread.join(t3)
        
        elapsed := time.duration_milliseconds(time.since(start))
        
        thread.destroy(t1)
        thread.destroy(t2)
        thread.destroy(t3)
        
        // Expected: sum of squares 1-10 = 385
        expected := 385
        
        fmt.printf("Processed %d items in %d ms\n", count, int(elapsed))
        fmt.printf("Total: %d (expected: %d)\n", total, expected)
        
        // Pipeline overlaps work, so faster than sequential
        if total == expected && count == 10 {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Pipeline Pattern ---")
    fmt.println()
    fmt.println("Structure:")
    fmt.println("  [Producer] -> [Channel] -> [Stage 2] -> [Channel] -> [Consumer]")
    fmt.println()
    fmt.println("Key features:")
    fmt.println("  - Bounded channels prevent memory growth")
    fmt.println("  - Graceful shutdown via channel close")
    fmt.println("  - Stages run at different speeds (backpressure)")
    fmt.println()
    fmt.println("Use cases:")
    fmt.println("  - Data processing pipelines")
    fmt.println("  - ETL (Extract, Transform, Load)")
    fmt.println("  - Video/audio processing")
    fmt.println("  - Network packet processing")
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
    fmt.println("Example 42 completed!")
}
