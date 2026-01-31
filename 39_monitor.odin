/*
    Example 39: Monitor Pattern - Encapsulated Synchronization
    ============================================================
    
    A monitor is an object that encapsulates both data and the
    synchronization needed to access it safely.
    
    KEY CONCEPTS:
    -------------
    1. Monitor = data + mutex + condition variables
    2. All access through monitor procedures
    3. Automatic locking/unlocking
    4. Condition variables for waiting
    
    DESIGN PATTERN:
    ---------------
    - Private data, public methods
    - Methods acquire lock on entry, release on exit
    - Condition variables for complex synchronization
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// BOUNDED QUEUE MONITOR
// ============================================================================
QUEUE_SIZE :: 5

Queue_Monitor :: struct {
    // Data
    buffer:    [QUEUE_SIZE]int,
    head:      int,
    tail:      int,
    count:     int,
    
    // Synchronization
    mutex:     sync.Mutex,
    not_empty: sync.Cond,
    not_full:  sync.Cond,
    
    // Stats
    items_put: int,
    items_got: int,
}

// Put an item (blocks if full)
queue_put :: proc(q: ^Queue_Monitor, item: int) {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    
    // Wait while full
    for q.count >= QUEUE_SIZE {
        sync.cond_wait(&q.not_full, &q.mutex)
    }
    
    q.buffer[q.tail] = item
    q.tail = (q.tail + 1) % QUEUE_SIZE
    q.count += 1
    q.items_put += 1
    
    // Signal that queue is not empty
    sync.cond_signal(&q.not_empty)
}

// Get an item (blocks if empty)
queue_get :: proc(q: ^Queue_Monitor) -> int {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    
    // Wait while empty
    for q.count == 0 {
        sync.cond_wait(&q.not_empty, &q.mutex)
    }
    
    item := q.buffer[q.head]
    q.head = (q.head + 1) % QUEUE_SIZE
    q.count -= 1
    q.items_got += 1
    
    // Signal that queue is not full
    sync.cond_signal(&q.not_full)
    
    return item
}

// Non-blocking get
queue_try_get :: proc(q: ^Queue_Monitor) -> (int, bool) {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    
    if q.count == 0 do return 0, false
    
    item := q.buffer[q.head]
    q.head = (q.head + 1) % QUEUE_SIZE
    q.count -= 1
    q.items_got += 1
    
    sync.cond_signal(&q.not_full)
    return item, true
}

queue_size :: proc(q: ^Queue_Monitor) -> int {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    return q.count
}

// ============================================================================
// BANK ACCOUNT MONITOR
// ============================================================================
Account_Monitor :: struct {
    balance:      int,
    mutex:        sync.Mutex,
    can_withdraw: sync.Cond,
    transactions: int,
}

account_deposit :: proc(a: ^Account_Monitor, amount: int) {
    sync.mutex_lock(&a.mutex)
    defer sync.mutex_unlock(&a.mutex)
    
    a.balance += amount
    a.transactions += 1
    
    // Wake up threads waiting to withdraw
    sync.cond_broadcast(&a.can_withdraw)
}

// Blocks until sufficient funds
account_withdraw :: proc(a: ^Account_Monitor, amount: int) {
    sync.mutex_lock(&a.mutex)
    defer sync.mutex_unlock(&a.mutex)
    
    for a.balance < amount {
        sync.cond_wait(&a.can_withdraw, &a.mutex)
    }
    
    a.balance -= amount
    a.transactions += 1
}

account_balance :: proc(a: ^Account_Monitor) -> int {
    sync.mutex_lock(&a.mutex)
    defer sync.mutex_unlock(&a.mutex)
    return a.balance
}

// ============================================================================
// WORKERS
// ============================================================================
Queue_Producer_Data :: struct {
    queue: ^Queue_Monitor,
    id:    int,
    count: int,
}

queue_producer :: proc(t: ^thread.Thread) {
    data := cast(^Queue_Producer_Data)t.data
    
    for i in 1..=data.count {
        item := data.id * 100 + i
        queue_put(data.queue, item)
        fmt.printf("[Producer %d] Put %d\n", data.id, item)
        time.sleep(10 * time.Millisecond)
    }
}

queue_consumer :: proc(t: ^thread.Thread) {
    data := cast(^Queue_Producer_Data)t.data
    
    for _ in 0..<data.count {
        item := queue_get(data.queue)
        fmt.printf("[Consumer %d] Got %d\n", data.id, item)
        time.sleep(15 * time.Millisecond)
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 39: Monitor Pattern")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Bounded queue monitor
    // ========================================================================
    fmt.println("--- Test 1: Bounded Queue Monitor ---")
    fmt.println()
    
    {
        queue: Queue_Monitor
        
        prod_data := [2]Queue_Producer_Data{
            {queue = &queue, id = 1, count = 5},
            {queue = &queue, id = 2, count = 5},
        }
        cons_data := [2]Queue_Producer_Data{
            {queue = &queue, id = 1, count = 5},
            {queue = &queue, id = 2, count = 5},
        }
        
        threads: [4]^thread.Thread
        
        // Start producers
        threads[0] = thread.create(queue_producer)
        threads[0].data = &prod_data[0]
        threads[1] = thread.create(queue_producer)
        threads[1].data = &prod_data[1]
        
        // Start consumers
        threads[2] = thread.create(queue_consumer)
        threads[2].data = &cons_data[0]
        threads[3] = thread.create(queue_consumer)
        threads[3].data = &cons_data[1]
        
        for t in threads do thread.start(t)
        for t in threads do thread.join(t)
        for t in threads do thread.destroy(t)
        
        fmt.printf("\nItems put: %d, Items got: %d\n",
                   queue.items_put, queue.items_got)
        
        if queue.items_put == 10 && queue.items_got == 10 && queue.count == 0 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Bank account monitor
    // ========================================================================
    fmt.println("--- Test 2: Bank Account Monitor ---")
    fmt.println()
    
    {
        account: Account_Monitor
        account.balance = 100
        
        // Depositor thread - deposits 5 x 100 = 500
        depositor := thread.create(proc(t: ^thread.Thread) {
            acc := cast(^Account_Monitor)t.data
            
            for _ in 0..<5 {
                time.sleep(20 * time.Millisecond)
                account_deposit(acc, 100)
                fmt.printf("[Depositor] Deposited 100, balance = %d\n",
                           account_balance(acc))
            }
        })
        depositor.data = &account
        
        // Withdrawer thread - withdraws 3 x 150 = 450
        // Total available: 100 + 500 = 600, needs 450
        withdrawer := thread.create(proc(t: ^thread.Thread) {
            acc := cast(^Account_Monitor)t.data
            
            for _ in 0..<3 {
                fmt.println("[Withdrawer] Trying to withdraw 150...")
                account_withdraw(acc, 150)
                fmt.printf("[Withdrawer] Withdrew 150, balance = %d\n",
                           account_balance(acc))
            }
        })
        withdrawer.data = &account
        
        thread.start(depositor)
        thread.start(withdrawer)
        
        thread.join(depositor)
        thread.join(withdrawer)
        
        thread.destroy(depositor)
        thread.destroy(withdrawer)
        
        // Initial: 100, +5*100 = 600 total, -3*150 = -450 withdrawn
        // Expected final: 600 - 450 = 150
        expected := 100 + 5*100 - 3*150  // = 150
        
        fmt.printf("\nFinal balance: %d (expected: %d)\n", account.balance, expected)
        fmt.printf("Transactions: %d\n", account.transactions)
        
        // Verify final balance is correct
        if account.balance == expected {
            fmt.println("✓ Test 2 PASSED - Monitor kept balance consistent!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Monitor Pattern ---")
    fmt.println()
    fmt.println("Structure:")
    fmt.println("  - Private data (buffer, balance, etc.)")
    fmt.println("  - Mutex for mutual exclusion")
    fmt.println("  - Condition variables for waiting")
    fmt.println()
    fmt.println("Method pattern:")
    fmt.println("  proc method(m: ^Monitor) {")
    fmt.println("      mutex_lock(&m.mutex)")
    fmt.println("      defer mutex_unlock(&m.mutex)")
    fmt.println("      ")
    fmt.println("      for !condition {")
    fmt.println("          cond_wait(&m.cond, &m.mutex)")
    fmt.println("      }")
    fmt.println("      // ... do work ...")
    fmt.println("      cond_signal/broadcast(&m.cond)")
    fmt.println("  }")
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
    fmt.println("Example 39 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Monitor encapsulates data + synchronization
    2. All access through controlled methods
    3. Methods lock on entry, unlock on exit
    4. Use condition variables for blocking
    5. Always check condition in loop (spurious wakeups)
    6. Good for complex shared objects
*/
