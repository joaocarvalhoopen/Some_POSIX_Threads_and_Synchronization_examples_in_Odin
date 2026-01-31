/*
    Example 36: Work Stealing - Work Stealing Pattern
    ===================================================
    
    Work stealing is a load balancing technique where idle workers
    "steal" tasks from busy workers' queues.
    
    KEY CONCEPTS:
    -------------
    1. Per-worker task queues
    2. Stealing from other workers when idle
    3. Better load balancing for uneven workloads
    
    NOTE: This is a simplified demonstration of the concept.
    Production implementations use lock-free deques.
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"
import "core:math/rand"

// ============================================================================
// WORK STEALING POOL
// ============================================================================
MAX_TASKS :: 32

Work_Item :: struct {
    id:          int,
    work_amount: int,  // Simulated work units
    result:      int,
    completed:   bool,
}

Worker_Queue :: struct {
    items:  [MAX_TASKS]^Work_Item,
    head:   int,  // Take from head (own work)
    tail:   int,  // Add at tail, steal from here too
    mutex:  sync.Mutex,
}

queue_push :: proc(q: ^Worker_Queue, item: ^Work_Item) -> bool {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    
    if q.tail - q.head >= MAX_TASKS do return false
    
    q.items[q.tail % MAX_TASKS] = item
    q.tail += 1
    return true
}

queue_pop :: proc(q: ^Worker_Queue) -> ^Work_Item {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    
    if q.head >= q.tail do return nil
    
    item := q.items[q.head % MAX_TASKS]
    q.head += 1
    return item
}

// Steal from the "back" of another worker's queue
queue_steal :: proc(q: ^Worker_Queue) -> ^Work_Item {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    
    if q.head >= q.tail do return nil
    
    q.tail -= 1
    item := q.items[q.tail % MAX_TASKS]
    return item
}

queue_size :: proc(q: ^Worker_Queue) -> int {
    sync.mutex_lock(&q.mutex)
    defer sync.mutex_unlock(&q.mutex)
    return q.tail - q.head
}

// ============================================================================
// WORK STEALING WORKER
// ============================================================================
Steal_Worker :: struct {
    id:          int,
    my_queue:    ^Worker_Queue,
    all_queues:  []Worker_Queue,
    num_workers: int,
    running:     ^bool,
    
    // Stats
    processed:   int,
    stolen:      int,
}

do_work :: proc(item: ^Work_Item) {
    // Simulate variable work
    time.sleep(time.Duration(item.work_amount) * time.Millisecond)
    item.result = item.work_amount * 2
    item.completed = true
}

steal_worker_proc :: proc(t: ^thread.Thread) {
    w := cast(^Steal_Worker)t.data
    
    for sync.atomic_load(w.running) {
        // Try to get work from own queue
        item := queue_pop(w.my_queue)
        
        if item == nil {
            // Try to steal from other workers
            for i in 0..<w.num_workers {
                if i == w.id do continue
                
                item = queue_steal(&w.all_queues[i])
                if item != nil {
                    w.stolen += 1
                    fmt.printf("[Worker %d] Stole task %d from worker %d\n",
                               w.id, item.id, i)
                    break
                }
            }
        }
        
        if item != nil {
            fmt.printf("[Worker %d] Processing task %d (work=%d)\n",
                       w.id, item.id, item.work_amount)
            do_work(item)
            w.processed += 1
        } else {
            // No work available, yield
            thread.yield()
        }
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 36: Work Stealing Pattern")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 1
    
    // ========================================================================
    // TEST 1: Work stealing with uneven distribution
    // ========================================================================
    fmt.println("--- Test 1: Work Stealing Demonstration ---")
    fmt.println()
    
    {
        NUM_WORKERS :: 3
        NUM_TASKS :: 12
        
        // Create queues
        queues: [NUM_WORKERS]Worker_Queue
        
        // Create work items with varying work amounts
        work_items: [NUM_TASKS]Work_Item
        for i in 0..<NUM_TASKS {
            work_items[i] = Work_Item{
                id          = i + 1,
                work_amount = 10 + int(rand.int31_max(30)),
            }
        }
        
        // Distribute work unevenly - all to worker 0!
        fmt.println("Distributing all tasks to Worker 0 (uneven load):")
        for i in 0..<NUM_TASKS {
            queue_push(&queues[0], &work_items[i])
        }
        
        for i in 0..<NUM_WORKERS {
            fmt.printf("  Worker %d queue: %d tasks\n", i, queue_size(&queues[i]))
        }
        fmt.println()
        
        // Create workers
        running := true
        workers: [NUM_WORKERS]Steal_Worker
        threads: [NUM_WORKERS]^thread.Thread
        
        for i in 0..<NUM_WORKERS {
            workers[i] = Steal_Worker{
                id          = i,
                my_queue    = &queues[i],
                all_queues  = queues[:],
                num_workers = NUM_WORKERS,
                running     = &running,
            }
            threads[i] = thread.create(steal_worker_proc)
            threads[i].data = &workers[i]
        }
        
        // Start workers
        for t in threads do thread.start(t)
        
        // Wait for all tasks to complete
        for {
            all_done := true
            for &item in work_items {
                if !item.completed do all_done = false
            }
            if all_done do break
            time.sleep(10 * time.Millisecond)
        }
        
        // Stop workers
        sync.atomic_store(&running, false)
        time.sleep(50 * time.Millisecond)
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.println()
        fmt.println("Results:")
        for i in 0..<NUM_WORKERS {
            fmt.printf("  Worker %d: processed %d, stolen %d\n",
                       i, workers[i].processed, workers[i].stolen)
        }
        
        // Verify all completed
        all_completed := true
        for item in work_items {
            if !item.completed do all_completed = false
        }
        
        total_stolen := 0
        for w in workers {
            total_stolen += w.stolen
        }
        
        fmt.printf("\nTotal tasks stolen: %d\n", total_stolen)
        
        if all_completed && total_stolen > 0 {
            fmt.println("✓ Test 1 PASSED - Work stealing balanced the load!")
            tests_passed += 1
        } else if all_completed {
            fmt.println("✓ Test 1 PASSED (no stealing needed)")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Work Stealing Pattern ---")
    fmt.println()
    fmt.println("Problem:")
    fmt.println("  Static task distribution may cause imbalance")
    fmt.println("  Some workers finish early while others are overloaded")
    fmt.println()
    fmt.println("Solution: Work Stealing")
    fmt.println("  1. Each worker has its own task queue")
    fmt.println("  2. Worker takes from its queue first")
    fmt.println("  3. If queue empty, steal from other workers")
    fmt.println("  4. Steal from opposite end (reduces contention)")
    fmt.println()
    fmt.println("Benefits:")
    fmt.println("  - Automatic load balancing")
    fmt.println("  - Works well with recursive parallelism")
    fmt.println("  - Adapts to varying task durations")
    fmt.println()
    fmt.println("Production Notes:")
    fmt.println("  - Use lock-free deques for efficiency")
    fmt.println("  - Steal from random or least-loaded worker")
    fmt.println("  - This example uses simple locking")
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
    fmt.println("Example 36 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Work stealing dynamically balances load
    2. Each worker has its own queue
    3. Idle workers steal from busy workers
    4. Steal from opposite end reduces contention
    5. Good for unpredictable workloads
    6. Foundation of many parallel frameworks
*/
