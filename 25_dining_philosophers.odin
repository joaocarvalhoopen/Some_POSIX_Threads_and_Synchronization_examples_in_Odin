/*
    Example 25: Dining Philosophers - Classic Concurrency Problem
    ==============================================================
    
    The Dining Philosophers problem demonstrates deadlock and how
    to prevent it. Five philosophers sit around a table with a fork
    between each pair. To eat, a philosopher needs both adjacent forks.
    
    THE PROBLEM:
    ------------
    - 5 philosophers, 5 forks
    - Each philosopher alternates between thinking and eating
    - To eat: pick up left fork, then right fork
    - Deadlock: if all pick up left fork simultaneously!
    
    SOLUTIONS DEMONSTRATED:
    -----------------------
    1. Resource hierarchy (pick up lower-numbered fork first)
    2. Asymmetric solution (odd/even philosophers differ)
    
    KEY CONCEPTS:
    -------------
    - Deadlock conditions: mutual exclusion, hold & wait, 
      no preemption, circular wait
    - Breaking circular wait prevents deadlock
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

NUM_PHILOSOPHERS :: 5
MEALS_PER_PHILOSOPHER :: 3

Fork :: struct {
    mutex: sync.Mutex,
}

// ============================================================================
// DEADLOCK DEMONSTRATION (Don't use in production!)
// ============================================================================
Philosopher_Data :: struct {
    id:         int,
    left_fork:  ^Fork,
    right_fork: ^Fork,
    meals_eaten: int,
    mutex:      ^sync.Mutex,  // For updating shared state
}

// This uses try_lock to avoid deadlock (backing off if can't get both forks)
try_lock_philosopher :: proc(t: ^thread.Thread) {
    data := cast(^Philosopher_Data)t.data
    
    for meal in 1..=MEALS_PER_PHILOSOPHER {
        // Think
        fmt.printf("[Phil %d] Thinking...\n", data.id)
        time.sleep(10 * time.Millisecond)
        
        // Try to pick up left fork
        got_left := sync.mutex_try_lock(&data.left_fork.mutex)
        if !got_left {
            fmt.printf("[Phil %d] Left fork busy, backing off\n", data.id)
            time.sleep(5 * time.Millisecond)
            continue
        }
        fmt.printf("[Phil %d] Got left fork\n", data.id)
        
        // Small delay
        time.sleep(5 * time.Millisecond)
        
        // Try to pick up right fork
        got_right := sync.mutex_try_lock(&data.right_fork.mutex)
        if !got_right {
            sync.mutex_unlock(&data.left_fork.mutex)
            fmt.printf("[Phil %d] Right fork busy, releasing left\n", data.id)
            time.sleep(5 * time.Millisecond)
            continue
        }
        fmt.printf("[Phil %d] Got both forks, eating meal %d\n", data.id, meal)
        
        // Eat
        time.sleep(20 * time.Millisecond)
        
        // Put down forks
        sync.mutex_unlock(&data.right_fork.mutex)
        sync.mutex_unlock(&data.left_fork.mutex)
        
        sync.mutex_lock(data.mutex)
        data.meals_eaten += 1
        sync.mutex_unlock(data.mutex)
        
        fmt.printf("[Phil %d] Finished meal %d\n", data.id, meal)
    }
}

// ============================================================================
// SOLUTION 1: Resource Hierarchy
// ============================================================================
// Pick up the lower-numbered fork first, then higher-numbered
// This breaks the circular wait condition

safe_philosopher_hierarchy :: proc(t: ^thread.Thread) {
    data := cast(^Philosopher_Data)t.data
    
    // Determine fork ordering by ID
    // Philosopher N has forks N (left) and (N+1)%5 (right)
    left_id := data.id
    right_id := (data.id + 1) % NUM_PHILOSOPHERS
    
    // Always pick up lower-numbered fork first
    first_fork: ^Fork
    second_fork: ^Fork
    first_id, second_id: int
    
    if left_id < right_id {
        first_fork = data.left_fork
        second_fork = data.right_fork
        first_id = left_id
        second_id = right_id
    } else {
        first_fork = data.right_fork
        second_fork = data.left_fork
        first_id = right_id
        second_id = left_id
    }
    
    for meal in 1..=MEALS_PER_PHILOSOPHER {
        // Think
        time.sleep(10 * time.Millisecond)
        
        // Pick up lower-numbered fork first
        sync.mutex_lock(&first_fork.mutex)
        sync.mutex_lock(&second_fork.mutex)
        
        // Eat
        fmt.printf("[Phil %d] Eating meal %d (forks %d, %d)\n",
                   data.id, meal, first_id, second_id)
        time.sleep(20 * time.Millisecond)
        
        // Put down forks (order doesn't matter for unlocking)
        sync.mutex_unlock(&second_fork.mutex)
        sync.mutex_unlock(&first_fork.mutex)
        
        sync.mutex_lock(data.mutex)
        data.meals_eaten += 1
        sync.mutex_unlock(data.mutex)
    }
}

// ============================================================================
// SOLUTION 2: Asymmetric Solution
// ============================================================================
// Odd philosophers: pick up left first, then right
// Even philosophers: pick up right first, then left
// This also breaks circular wait

safe_philosopher_asymmetric :: proc(t: ^thread.Thread) {
    data := cast(^Philosopher_Data)t.data
    
    for meal in 1..=MEALS_PER_PHILOSOPHER {
        // Think
        time.sleep(10 * time.Millisecond)
        
        if data.id % 2 == 0 {
            // Even: right first, then left
            sync.mutex_lock(&data.right_fork.mutex)
            sync.mutex_lock(&data.left_fork.mutex)
        } else {
            // Odd: left first, then right
            sync.mutex_lock(&data.left_fork.mutex)
            sync.mutex_lock(&data.right_fork.mutex)
        }
        
        // Eat
        fmt.printf("[Phil %d] Eating meal %d\n", data.id, meal)
        time.sleep(20 * time.Millisecond)
        
        // Put down forks
        sync.mutex_unlock(&data.left_fork.mutex)
        sync.mutex_unlock(&data.right_fork.mutex)
        
        sync.mutex_lock(data.mutex)
        data.meals_eaten += 1
        sync.mutex_unlock(data.mutex)
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 25: Dining Philosophers Problem")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Resource Hierarchy Solution
    // ========================================================================
    fmt.println("--- Test 1: Resource Hierarchy Solution ---")
    fmt.println("(Pick up lower-numbered fork first)")
    fmt.println()
    
    {
        forks: [NUM_PHILOSOPHERS]Fork
        state_mutex: sync.Mutex
        philosopher_data: [NUM_PHILOSOPHERS]Philosopher_Data
        threads: [NUM_PHILOSOPHERS]^thread.Thread
        
        // Initialize philosopher data
        for i in 0..<NUM_PHILOSOPHERS {
            philosopher_data[i] = Philosopher_Data{
                id         = i,
                left_fork  = &forks[i],
                right_fork = &forks[(i + 1) % NUM_PHILOSOPHERS],
                meals_eaten = 0,
                mutex      = &state_mutex,
            }
        }
        
        // Start philosophers
        for i in 0..<NUM_PHILOSOPHERS {
            threads[i] = thread.create(safe_philosopher_hierarchy)
            threads[i].data = &philosopher_data[i]
            thread.start(threads[i])
        }
        
        // Wait for all to finish
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        // Verify all ate
        total_meals := 0
        for pd in philosopher_data {
            total_meals += pd.meals_eaten
        }
        expected := NUM_PHILOSOPHERS * MEALS_PER_PHILOSOPHER
        
        fmt.printf("\nTotal meals eaten: %d (expected: %d)\n", total_meals, expected)
        
        if total_meals == expected {
            fmt.println("✓ Test 1 PASSED - No deadlock!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Asymmetric Solution
    // ========================================================================
    fmt.println("--- Test 2: Asymmetric Solution ---")
    fmt.println("(Odd philosophers pick left first, even pick right first)")
    fmt.println()
    
    {
        forks: [NUM_PHILOSOPHERS]Fork
        state_mutex: sync.Mutex
        philosopher_data: [NUM_PHILOSOPHERS]Philosopher_Data
        threads: [NUM_PHILOSOPHERS]^thread.Thread
        
        for i in 0..<NUM_PHILOSOPHERS {
            philosopher_data[i] = Philosopher_Data{
                id         = i,
                left_fork  = &forks[i],
                right_fork = &forks[(i + 1) % NUM_PHILOSOPHERS],
                meals_eaten = 0,
                mutex      = &state_mutex,
            }
        }
        
        for i in 0..<NUM_PHILOSOPHERS {
            threads[i] = thread.create(safe_philosopher_asymmetric)
            threads[i].data = &philosopher_data[i]
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        total_meals := 0
        for pd in philosopher_data {
            total_meals += pd.meals_eaten
        }
        expected := NUM_PHILOSOPHERS * MEALS_PER_PHILOSOPHER
        
        fmt.printf("\nTotal meals eaten: %d (expected: %d)\n", total_meals, expected)
        
        if total_meals == expected {
            fmt.println("✓ Test 2 PASSED - No deadlock!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // DEADLOCK EXPLANATION
    // ========================================================================
    fmt.println("--- Deadlock Conditions ---")
    fmt.println()
    fmt.println("Four conditions for deadlock (all must hold):")
    fmt.println("  1. Mutual Exclusion: Resources can't be shared")
    fmt.println("  2. Hold and Wait: Hold resource while waiting for another")
    fmt.println("  3. No Preemption: Resources can't be taken away")
    fmt.println("  4. Circular Wait: A->B->C->...->A dependency cycle")
    fmt.println()
    fmt.println("Solutions break at least one condition:")
    fmt.println()
    fmt.println("Resource Hierarchy:")
    fmt.println("  - Always acquire locks in a global order")
    fmt.println("  - Breaks circular wait (no cycle possible)")
    fmt.println()
    fmt.println("Asymmetric:")
    fmt.println("  - Different threads use different acquisition orders")
    fmt.println("  - Breaks circular wait")
    fmt.println()
    fmt.println("Other approaches:")
    fmt.println("  - Arbitrator: Single coordinator grants forks")
    fmt.println("  - Chandy/Misra: Request-based with priorities")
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
    fmt.println("Example 25 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Dining Philosophers illustrates deadlock potential
    2. Resource hierarchy: always acquire in consistent order
    3. Asymmetric: different threads use different orders
    4. Breaking ANY deadlock condition prevents deadlock
    5. Timeouts can detect/recover but aren't ideal
    6. Design lock ordering BEFORE writing code
*/
