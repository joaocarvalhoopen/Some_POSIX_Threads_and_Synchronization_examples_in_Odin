/*
    Example 19: Bounded Buffer - Fixed-Size Thread-Safe Queue
    ===========================================================
    
    This example implements a bounded buffer (circular buffer) with
    blocking put and get operations.
    
    KEY CONCEPTS:
    -------------
    1. Bounded buffer with fixed capacity
    2. Blocking when full (for put) or empty (for get)
    3. Circular buffer implementation
    4. Try operations (non-blocking variants)
    
    BOUNDED BUFFER:
    ---------------
    A bounded buffer is a fixed-size queue where:
    - Producers block when buffer is full
    - Consumers block when buffer is empty
    - Uses a circular array for O(1) operations
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// BOUNDED BUFFER IMPLEMENTATION
// ============================================================================
BUFFER_CAPACITY :: 5

Bounded_Buffer :: struct($T: typeid) {
    data:      [BUFFER_CAPACITY]T,
    head:      int,           // Read position
    tail:      int,           // Write position  
    count:     int,           // Number of items
    mutex:     sync.Mutex,
    not_full:  sync.Cond,
    not_empty: sync.Cond,
}

buffer_init :: proc(b: ^Bounded_Buffer($T)) {
    b.head = 0
    b.tail = 0
    b.count = 0
}

// Put an item into the buffer (blocks if full)
buffer_put :: proc(b: ^Bounded_Buffer($T), item: T) {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    
    // Wait while buffer is full
    for b.count >= BUFFER_CAPACITY {
        sync.cond_wait(&b.not_full, &b.mutex)
    }
    
    // Add item at tail
    b.data[b.tail] = item
    b.tail = (b.tail + 1) % BUFFER_CAPACITY
    b.count += 1
    
    // Signal that buffer is not empty
    sync.cond_signal(&b.not_empty)
}

// Get an item from the buffer (blocks if empty)
buffer_get :: proc(b: ^Bounded_Buffer($T)) -> T {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    
    // Wait while buffer is empty
    for b.count == 0 {
        sync.cond_wait(&b.not_empty, &b.mutex)
    }
    
    // Remove item from head
    item := b.data[b.head]
    b.head = (b.head + 1) % BUFFER_CAPACITY
    b.count -= 1
    
    // Signal that buffer is not full
    sync.cond_signal(&b.not_full)
    
    return item
}

// Try to put (non-blocking) - returns false if full
buffer_try_put :: proc(b: ^Bounded_Buffer($T), item: T) -> bool {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    
    if b.count >= BUFFER_CAPACITY {
        return false  // Buffer full
    }
    
    b.data[b.tail] = item
    b.tail = (b.tail + 1) % BUFFER_CAPACITY
    b.count += 1
    
    sync.cond_signal(&b.not_empty)
    return true
}

// Try to get (non-blocking) - returns false if empty
buffer_try_get :: proc(b: ^Bounded_Buffer($T)) -> (T, bool) {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    
    if b.count == 0 {
        return T{}, false  // Buffer empty
    }
    
    item := b.data[b.head]
    b.head = (b.head + 1) % BUFFER_CAPACITY
    b.count -= 1
    
    sync.cond_signal(&b.not_full)
    return item, true
}

// Get current count (for monitoring)
buffer_count :: proc(b: ^Bounded_Buffer($T)) -> int {
    sync.mutex_lock(&b.mutex)
    defer sync.mutex_unlock(&b.mutex)
    return b.count
}

// ============================================================================
// TEST STRUCTURES
// ============================================================================
Work_Item :: struct {
    id:   int,
    data: int,
}

Producer_Work :: struct {
    buffer: ^Bounded_Buffer(Work_Item),
    count:  int,
    id:     int,
}

Consumer_Work :: struct {
    buffer:   ^Bounded_Buffer(Work_Item),
    consumed: int,
    sum:      int,
    stop:     ^bool,
}

producer :: proc(t: ^thread.Thread) {
    work := cast(^Producer_Work)t.data
    
    for i in 0..<work.count {
        item := Work_Item{id = work.id * 100 + i, data = i + 1}
        buffer_put(work.buffer, item)
        fmt.printf("[P%d] Put item %d (data=%d), buffer size=%d\n",
                   work.id, item.id, item.data, buffer_count(work.buffer))
        time.sleep(10 * time.Millisecond)
    }
}

consumer :: proc(t: ^thread.Thread) {
    work := cast(^Consumer_Work)t.data
    
    for !sync.atomic_load(work.stop) {
        item, ok := buffer_try_get(work.buffer)
        if ok {
            work.consumed += 1
            work.sum += item.data
            fmt.printf("[C%d] Got item %d (data=%d)\n", t.user_index, item.id, item.data)
        } else {
            time.sleep(5 * time.Millisecond)
        }
    }
    
    // Drain remaining items
    for {
        item, ok := buffer_try_get(work.buffer)
        if !ok do break
        work.consumed += 1
        work.sum += item.data
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 19: Bounded Buffer - Fixed-Size Thread-Safe Queue")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Basic blocking operations
    // ========================================================================
    fmt.println("--- Test 1: Basic Blocking Operations ---")
    fmt.println()
    
    {
        buffer: Bounded_Buffer(int)
        buffer_init(&buffer)
        
        // Put some items
        for i in 1..=3 {
            buffer_put(&buffer, i * 10)
            fmt.printf("Put %d, count = %d\n", i * 10, buffer_count(&buffer))
        }
        
        // Get them back
        for _ in 0..<3 {
            val := buffer_get(&buffer)
            fmt.printf("Got %d, count = %d\n", val, buffer_count(&buffer))
        }
        
        if buffer_count(&buffer) == 0 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Multi-threaded producer/consumer
    // ========================================================================
    fmt.println("--- Test 2: Multi-Threaded Producer/Consumer ---")
    fmt.println()
    fmt.printf("Buffer capacity: %d\n", BUFFER_CAPACITY)
    fmt.println()
    
    {
        buffer: Bounded_Buffer(Work_Item)
        buffer_init(&buffer)
        
        stop_flag := false
        
        // 2 producers, each producing 5 items
        NUM_PRODUCERS :: 2
        ITEMS_PER_PRODUCER :: 5
        
        prod_work: [NUM_PRODUCERS]Producer_Work
        prod_threads: [NUM_PRODUCERS]^thread.Thread
        
        cons_work := Consumer_Work{buffer = &buffer, consumed = 0, sum = 0, stop = &stop_flag}
        cons_thread := thread.create(consumer)
        cons_thread.data = &cons_work
        cons_thread.user_index = 1
        
        // Start consumer first
        thread.start(cons_thread)
        
        // Start producers
        for i in 0..<NUM_PRODUCERS {
            prod_work[i] = Producer_Work{buffer = &buffer, count = ITEMS_PER_PRODUCER, id = i + 1}
            prod_threads[i] = thread.create(producer)
            prod_threads[i].data = &prod_work[i]
            thread.start(prod_threads[i])
        }
        
        // Wait for producers
        for i in 0..<NUM_PRODUCERS {
            thread.join(prod_threads[i])
            thread.destroy(prod_threads[i])
        }
        
        // Give consumer time to process, then stop
        time.sleep(100 * time.Millisecond)
        sync.atomic_store(&stop_flag, true)
        
        thread.join(cons_thread)
        thread.destroy(cons_thread)
        
        expected_items := NUM_PRODUCERS * ITEMS_PER_PRODUCER
        expected_sum := NUM_PRODUCERS * (1 + 2 + 3 + 4 + 5)  // Sum of data values
        
        fmt.printf("\nConsumed: %d items (expected: %d)\n", cons_work.consumed, expected_items)
        fmt.printf("Sum: %d (expected: %d)\n", cons_work.sum, expected_sum)
        
        if cons_work.consumed == expected_items && cons_work.sum == expected_sum {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // IMPLEMENTATION NOTES
    // ========================================================================
    fmt.println("--- Bounded Buffer Implementation Notes ---")
    fmt.println()
    fmt.println("Structure:")
    fmt.println("  - Circular array (fixed size)")
    fmt.println("  - head: next position to read")
    fmt.println("  - tail: next position to write")
    fmt.println("  - count: number of items")
    fmt.println()
    fmt.println("Operations:")
    fmt.println("  - put(): O(1), blocks if full")
    fmt.println("  - get(): O(1), blocks if empty")
    fmt.println("  - try_put/try_get: Non-blocking variants")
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
    fmt.println("Example 19 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Bounded buffer limits memory usage (fixed capacity)
    2. Blocking operations for natural flow control
    3. Non-blocking try_ variants for polling patterns
    4. Circular buffer for O(1) insert/remove
    5. Two condition variables: not_full and not_empty
    6. Generic implementation works with any type
*/
