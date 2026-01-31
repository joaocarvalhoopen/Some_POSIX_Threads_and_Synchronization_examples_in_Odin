/*
    Example 37: Ticket Mutex - Fair Locking
    =========================================
    
    A ticket mutex ensures fairness by using a ticket system like
    at a bakery - threads are served in the order they arrive.
    
    KEY CONCEPTS:
    -------------
    1. sync.Ticket_Mutex - Fair mutual exclusion
    2. ticket_mutex_lock() - Get ticket and wait
    3. ticket_mutex_unlock() - Serve next ticket
    4. ticket_mutex_guard() - RAII-style locking
    
    REGULAR MUTEX vs TICKET MUTEX:
    ------------------------------
    Regular Mutex: Threads may acquire lock in any order
    Ticket Mutex: Threads acquire lock in arrival order
    
    USE CASES:
    ----------
    - When fairness is important
    - Preventing starvation
    - Order-dependent processing
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// EXAMPLE: FAIR COUNTER
// ============================================================================
Fair_Counter :: struct {
    mutex:    sync.Ticket_Mutex,
    value:    int,
    sequence: [20]int,  // Track order of access
    seq_idx:  int,
}

counter_worker :: proc(t: ^thread.Thread) {
    counter := cast(^Fair_Counter)t.data
    id := t.user_index
    
    for _ in 0..<4 {
        // Small random delay before attempting lock
        time.sleep(time.Duration(id * 5) * time.Millisecond)
        
        sync.ticket_mutex_lock(&counter.mutex)
        
        // Record which thread accessed in order
        if counter.seq_idx < 20 {
            counter.sequence[counter.seq_idx] = id
            counter.seq_idx += 1
        }
        
        counter.value += 1
        fmt.printf("[Thread %d] Counter = %d\n", id, counter.value)
        
        time.sleep(10 * time.Millisecond)
        
        sync.ticket_mutex_unlock(&counter.mutex)
    }
}

// ============================================================================
// FAIR TASK QUEUE
// ============================================================================
Task_Queue :: struct {
    mutex:     sync.Ticket_Mutex,
    tasks:     [100]int,
    head:      int,
    tail:      int,
    processed: int,
}

queue_add :: proc(q: ^Task_Queue, task: int) {
    sync.ticket_mutex_lock(&q.mutex)
    defer sync.ticket_mutex_unlock(&q.mutex)
    
    q.tasks[q.tail % 100] = task
    q.tail += 1
}

queue_get :: proc(q: ^Task_Queue) -> (int, bool) {
    sync.ticket_mutex_lock(&q.mutex)
    defer sync.ticket_mutex_unlock(&q.mutex)
    
    if q.head >= q.tail do return 0, false
    
    task := q.tasks[q.head % 100]
    q.head += 1
    q.processed += 1
    return task, true
}

queue_worker :: proc(t: ^thread.Thread) {
    q := cast(^Task_Queue)t.data
    id := t.user_index
    count := 0
    
    for {
        task, ok := queue_get(q)
        if !ok do break
        
        fmt.printf("[Worker %d] Got task %d\n", id, task)
        count += 1
        time.sleep(5 * time.Millisecond)
    }
    
    fmt.printf("[Worker %d] Processed %d tasks\n", id, count)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 37: Ticket Mutex - Fair Locking")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Fair counter access
    // ========================================================================
    fmt.println("--- Test 1: Fair Counter Access ---")
    fmt.println()
    
    {
        counter: Fair_Counter
        
        threads: [5]^thread.Thread
        for i in 0..<5 {
            threads[i] = thread.create(counter_worker)
            threads[i].data = &counter
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        expected := 5 * 4  // 5 threads x 4 increments
        
        fmt.printf("\nFinal counter: %d (expected: %d)\n", counter.value, expected)
        fmt.print("Access sequence: ")
        for i in 0..<min(counter.seq_idx, 10) {
            fmt.printf("%d ", counter.sequence[i])
        }
        fmt.println("...")
        
        if counter.value == expected {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Fair task distribution
    // ========================================================================
    fmt.println("--- Test 2: Fair Task Queue ---")
    fmt.println()
    
    {
        q: Task_Queue
        
        // Add tasks
        for i in 1..=20 {
            queue_add(&q, i)
        }
        
        threads: [4]^thread.Thread
        for i in 0..<4 {
            threads[i] = thread.create(queue_worker)
            threads[i].data = &q
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("\nTasks processed: %d (expected: 20)\n", q.processed)
        
        if q.processed == 20 {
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
    fmt.println("--- Ticket Mutex Explanation ---")
    fmt.println()
    fmt.println("How it works (like a bakery):")
    fmt.println("  1. Thread arrives, takes a ticket number")
    fmt.println("  2. Waits until 'now serving' matches its ticket")
    fmt.println("  3. Enters critical section")
    fmt.println("  4. On unlock, increments 'now serving'")
    fmt.println()
    fmt.println("Properties:")
    fmt.println("  - FIFO ordering (first come, first served)")
    fmt.println("  - No starvation possible")
    fmt.println("  - Slightly higher overhead than regular mutex")
    fmt.println("  - Uses spinlock (busy-wait)")
    fmt.println()
    fmt.println("API:")
    fmt.println("  ticket_mutex_lock(&m)")
    fmt.println("  ticket_mutex_unlock(&m)")
    fmt.println("  ticket_mutex_guard(&m)  // RAII-style")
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
    fmt.println("Example 37 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Ticket mutex guarantees FIFO lock acquisition
    2. Prevents thread starvation
    3. Uses ticket + serving counter mechanism
    4. Higher overhead than regular mutex
    5. Good when fairness is required
    6. Uses spinlock - best for short critical sections
*/
