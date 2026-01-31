/*
    Example 18: Producer-Consumer Pattern
    ======================================
    
    This example demonstrates the classic producer-consumer pattern
    using condition variables.
    
    KEY CONCEPTS:
    -------------
    1. Producer: Creates items and adds them to a shared buffer
    2. Consumer: Removes items from the buffer and processes them
    3. Synchronization: Using conditions to coordinate
    4. Full/Empty conditions: Blocking when buffer is full or empty
    
    THE PATTERN:
    ------------
    - Producers wait when buffer is FULL
    - Consumers wait when buffer is EMPTY
    - Use condition variables to signal state changes
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// UNBOUNDED QUEUE (Simple version)
// ============================================================================
QUEUE_SIZE :: 10

Item :: struct {
    id:    int,
    value: int,
}

Producer_Consumer_Queue :: struct {
    items:     [QUEUE_SIZE]Item,
    head:      int,      // Index to read from
    tail:      int,      // Index to write to
    count:     int,      // Number of items in queue
    mutex:     sync.Mutex,
    not_empty: sync.Cond,  // Signaled when queue becomes non-empty
    not_full:  sync.Cond,  // Signaled when queue becomes non-full
    closed:    bool,
}

queue_init :: proc(q: ^Producer_Consumer_Queue) {
    q.head = 0
    q.tail = 0
    q.count = 0
    q.closed = false
}

queue_push :: proc(q: ^Producer_Consumer_Queue, item: Item) -> bool {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    
    // Wait while queue is full (and not closed)
    for q.count >= QUEUE_SIZE && !q.closed {
        sync.cond_wait(&q.not_full, &q.mutex)
    }
    
    if q.closed {
        return false
    }
    
    // Add item
    q.items[q.tail] = item
    q.tail = (q.tail + 1) % QUEUE_SIZE
    q.count += 1
    
    // Signal that queue is no longer empty
    sync.cond_signal(&q.not_empty)
    
    return true
}

queue_pop :: proc(q: ^Producer_Consumer_Queue) -> (Item, bool) {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    
    // Wait while queue is empty (and not closed, or has items)
    for q.count == 0 && !q.closed {
        sync.cond_wait(&q.not_empty, &q.mutex)
    }
    
    if q.count == 0 && q.closed {
        return Item{}, false
    }
    
    // Remove item
    item := q.items[q.head]
    q.head = (q.head + 1) % QUEUE_SIZE
    q.count -= 1
    
    // Signal that queue is no longer full
    sync.cond_signal(&q.not_full)
    
    return item, true
}

queue_close :: proc(q: ^Producer_Consumer_Queue) {
    sync.mutex_lock(&q.mutex)
    q.closed = true
    sync.mutex_unlock(&q.mutex)
    
    // Wake up all waiters so they can see the queue is closed
    sync.cond_broadcast(&q.not_empty)
    sync.cond_broadcast(&q.not_full)
}

// ============================================================================
// PRODUCER AND CONSUMER WORKERS
// ============================================================================
Producer_Data :: struct {
    queue:         ^Producer_Consumer_Queue,
    id:            int,
    items_to_produce: int,
    items_produced:   int,
}

Consumer_Data :: struct {
    queue:          ^Producer_Consumer_Queue,
    id:             int,
    items_consumed: int,
    sum:            int,
}

producer_worker :: proc(t: ^thread.Thread) {
    data := cast(^Producer_Data)t.data
    
    for i in 0..<data.items_to_produce {
        item := Item{
            id    = data.id * 1000 + i,
            value = (data.id + 1) * 10 + i,
        }
        
        if queue_push(data.queue, item) {
            sync.atomic_add(&data.items_produced, 1)
            fmt.printf("[Producer %d] Produced item %d (value=%d)\n",
                       data.id, item.id, item.value)
        } else {
            fmt.printf("[Producer %d] Queue closed, stopping\n", data.id)
            break
        }
        
        // Simulate production time
        time.sleep(5 * time.Millisecond)
    }
    
    fmt.printf("[Producer %d] Finished, produced %d items\n",
               data.id, data.items_produced)
}

consumer_worker :: proc(t: ^thread.Thread) {
    data := cast(^Consumer_Data)t.data
    
    for {
        item, ok := queue_pop(data.queue)
        if !ok {
            fmt.printf("[Consumer %d] Queue closed, stopping\n", data.id)
            break
        }
        
        sync.atomic_add(&data.items_consumed, 1)
        sync.atomic_add(&data.sum, item.value)
        
        fmt.printf("[Consumer %d] Consumed item %d (value=%d)\n",
                   data.id, item.id, item.value)
        
        // Simulate processing time
        time.sleep(10 * time.Millisecond)
    }
    
    fmt.printf("[Consumer %d] Finished, consumed %d items\n",
               data.id, data.items_consumed)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 18: Producer-Consumer Pattern")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 1
    
    NUM_PRODUCERS :: 2
    NUM_CONSUMERS :: 3
    ITEMS_PER_PRODUCER :: 5
    
    fmt.printf("Configuration:\n")
    fmt.printf("  - %d producers, each producing %d items\n", 
               NUM_PRODUCERS, ITEMS_PER_PRODUCER)
    fmt.printf("  - %d consumers\n", NUM_CONSUMERS)
    fmt.printf("  - Queue capacity: %d\n", QUEUE_SIZE)
    fmt.println()
    
    // ========================================================================
    // SETUP
    // ========================================================================
    queue: Producer_Consumer_Queue
    queue_init(&queue)
    
    producer_data: [NUM_PRODUCERS]Producer_Data
    consumer_data: [NUM_CONSUMERS]Consumer_Data
    
    producer_threads: [NUM_PRODUCERS]^thread.Thread
    consumer_threads: [NUM_CONSUMERS]^thread.Thread
    
    // ========================================================================
    // START CONSUMERS (they'll wait for items)
    // ========================================================================
    fmt.println("--- Starting consumers ---")
    for i in 0..<NUM_CONSUMERS {
        consumer_data[i] = Consumer_Data{
            queue          = &queue,
            id             = i + 1,
            items_consumed = 0,
            sum            = 0,
        }
        consumer_threads[i] = thread.create(consumer_worker)
        consumer_threads[i].data = &consumer_data[i]
        thread.start(consumer_threads[i])
    }
    
    // ========================================================================
    // START PRODUCERS
    // ========================================================================
    fmt.println("--- Starting producers ---")
    for i in 0..<NUM_PRODUCERS {
        producer_data[i] = Producer_Data{
            queue             = &queue,
            id                = i + 1,
            items_to_produce  = ITEMS_PER_PRODUCER,
            items_produced    = 0,
        }
        producer_threads[i] = thread.create(producer_worker)
        producer_threads[i].data = &producer_data[i]
        thread.start(producer_threads[i])
    }
    fmt.println()
    
    // ========================================================================
    // WAIT FOR PRODUCERS TO FINISH
    // ========================================================================
    for i in 0..<NUM_PRODUCERS {
        thread.join(producer_threads[i])
        thread.destroy(producer_threads[i])
    }
    fmt.println()
    fmt.println("--- All producers finished, closing queue ---")
    
    // Close the queue to signal consumers to stop
    queue_close(&queue)
    
    // ========================================================================
    // WAIT FOR CONSUMERS TO FINISH
    // ========================================================================
    for i in 0..<NUM_CONSUMERS {
        thread.join(consumer_threads[i])
        thread.destroy(consumer_threads[i])
    }
    fmt.println()
    
    // ========================================================================
    // VERIFY RESULTS
    // ========================================================================
    total_produced := 0
    for i in 0..<NUM_PRODUCERS {
        total_produced += producer_data[i].items_produced
    }
    
    total_consumed := 0
    total_sum := 0
    for i in 0..<NUM_CONSUMERS {
        total_consumed += consumer_data[i].items_consumed
        total_sum += consumer_data[i].sum
    }
    
    expected_items := NUM_PRODUCERS * ITEMS_PER_PRODUCER
    
    fmt.println("============================================================")
    fmt.println("RESULTS")
    fmt.println("============================================================")
    fmt.printf("Total produced: %d\n", total_produced)
    fmt.printf("Total consumed: %d\n", total_consumed)
    fmt.printf("Expected: %d\n", expected_items)
    fmt.printf("Sum of values: %d\n", total_sum)
    
    if total_produced == expected_items && total_consumed == expected_items {
        fmt.println("✓ Test PASSED - All items produced and consumed!")
        tests_passed += 1
    } else {
        fmt.println("✗ Test FAILED - Mismatch in item counts!")
    }
    fmt.println()
    
    // ========================================================================
    // PATTERN EXPLANATION
    // ========================================================================
    fmt.println("--- Producer-Consumer Pattern Summary ---")
    fmt.println()
    fmt.println("Producer:")
    fmt.println("  1. Lock mutex")
    fmt.println("  2. While buffer full: wait(not_full)")
    fmt.println("  3. Add item to buffer")
    fmt.println("  4. Signal(not_empty)")
    fmt.println("  5. Unlock mutex")
    fmt.println()
    fmt.println("Consumer:")
    fmt.println("  1. Lock mutex")
    fmt.println("  2. While buffer empty: wait(not_empty)")
    fmt.println("  3. Remove item from buffer")
    fmt.println("  4. Signal(not_full)")
    fmt.println("  5. Unlock mutex")
    fmt.println()
    
    fmt.println("============================================================")
    fmt.printf("Tests passed: %d/%d\n", tests_passed, total_tests)
    fmt.println("Example 18 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Producer-consumer is a fundamental concurrency pattern
    2. Use two condition variables: not_empty and not_full
    3. Producers signal not_empty, wait on not_full
    4. Consumers signal not_full, wait on not_empty
    5. Close the queue to gracefully shutdown consumers
    6. Always check conditions in a loop (spurious wakeups)
*/
