/*
    Example 40: Atomic Operations - Lock-Free Programming
    =======================================================
    
    This final example covers atomic operations, the foundation
    of lock-free concurrent programming.
    
    KEY CONCEPTS:
    -------------
    1. sync.atomic_* functions
    2. Load, store, add, sub, exchange
    3. Compare-and-swap (CAS)
    4. Memory ordering
    
    WHEN TO USE:
    ------------
    - Simple counters and flags
    - Lock-free data structures
    - Performance-critical code
    - When mutex overhead is too high
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// ATOMIC COUNTER
// ============================================================================
Atomic_Counter :: struct {
    value: int,
}

counter_increment :: proc(c: ^Atomic_Counter) {
    sync.atomic_add(&c.value, 1)
}

counter_decrement :: proc(c: ^Atomic_Counter) {
    sync.atomic_sub(&c.value, 1)
}

counter_get :: proc(c: ^Atomic_Counter) -> int {
    return sync.atomic_load(&c.value)
}

counter_set :: proc(c: ^Atomic_Counter, val: int) {
    sync.atomic_store(&c.value, val)
}

counter_worker :: proc(t: ^thread.Thread) {
    counter := cast(^Atomic_Counter)t.data
    
    for _ in 0..<1000 {
        counter_increment(counter)
    }
}

// ============================================================================
// ATOMIC FLAG (Spinlock-like)
// ============================================================================
Atomic_Flag :: struct {
    flag: bool,
}

flag_test_and_set :: proc(f: ^Atomic_Flag) -> bool {
    old := sync.atomic_exchange(&f.flag, true)
    return old
}

flag_clear :: proc(f: ^Atomic_Flag) {
    sync.atomic_store(&f.flag, false)
}

// Simple spinlock using flag
spinlock_lock :: proc(f: ^Atomic_Flag) {
    for flag_test_and_set(f) {
        // Spin until we get the lock
        sync.cpu_relax()
    }
}

spinlock_unlock :: proc(f: ^Atomic_Flag) {
    flag_clear(f)
}

// ============================================================================
// COMPARE AND SWAP
// ============================================================================
// CAS: if value == expected, set to new and return true
// Otherwise, return false (and update expected with current value)

cas_increment_if_less :: proc(val: ^int, limit: int) -> bool {
    for {
        current := sync.atomic_load(val)
        if current >= limit do return false
        
        // Try to increment
        old, ok := sync.atomic_compare_exchange_weak(val, current, current + 1)
        if ok do return true
        // If failed, loop and try again (current changed)
    }
}

// ============================================================================
// LOCK-FREE STACK (simplified)
// ============================================================================
Stack_Node :: struct {
    value: int,
    next:  ^Stack_Node,
}

Lock_Free_Stack :: struct {
    head:    ^Stack_Node,
    pushed:  int,
    popped:  int,
}

stack_push :: proc(s: ^Lock_Free_Stack, value: int) {
    node := new(Stack_Node)
    node.value = value
    
    for {
        old_head := sync.atomic_load(&s.head)
        node.next = old_head
        
        _, ok := sync.atomic_compare_exchange_weak(&s.head, old_head, node)
        if ok {
            sync.atomic_add(&s.pushed, 1)
            return
        }
        sync.cpu_relax()
    }
}

stack_pop :: proc(s: ^Lock_Free_Stack) -> (int, bool) {
    for {
        old_head := sync.atomic_load(&s.head)
        if old_head == nil do return 0, false
        
        new_head := old_head.next
        
        _, ok := sync.atomic_compare_exchange_weak(&s.head, old_head, new_head)
        if ok {
            value := old_head.value
            free(old_head)
            sync.atomic_add(&s.popped, 1)
            return value, true
        }
        sync.cpu_relax()
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 40: Atomic Operations - Lock-Free Programming")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 4
    
    // ========================================================================
    // TEST 1: Atomic counter
    // ========================================================================
    fmt.println("--- Test 1: Atomic Counter ---")
    fmt.println()
    
    {
        counter: Atomic_Counter
        
        threads: [4]^thread.Thread
        for i in 0..<4 {
            threads[i] = thread.create(counter_worker)
            threads[i].data = &counter
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        expected := 4 * 1000
        actual := counter_get(&counter)
        
        fmt.printf("Final count: %d (expected: %d)\n", actual, expected)
        
        if actual == expected {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Spinlock with atomic flag
    // ========================================================================
    fmt.println("--- Test 2: Spinlock with Atomic Flag ---")
    fmt.println()
    
    {
        Spinlock_Data :: struct {
            flag:  Atomic_Flag,
            value: int,
        }
        
        data: Spinlock_Data
        
        threads: [4]^thread.Thread
        for i in 0..<4 {
            threads[i] = thread.create(proc(t: ^thread.Thread) {
                d := cast(^Spinlock_Data)t.data
                
                for _ in 0..<500 {
                    spinlock_lock(&d.flag)
                    d.value += 1
                    spinlock_unlock(&d.flag)
                }
            })
            threads[i].data = &data
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        expected := 4 * 500
        
        fmt.printf("Final value: %d (expected: %d)\n", data.value, expected)
        
        if data.value == expected {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Compare-and-swap
    // ========================================================================
    fmt.println("--- Test 3: Compare-and-Swap ---")
    fmt.println()
    
    {
        value := 0
        limit := 100
        
        threads: [10]^thread.Thread
        for i in 0..<10 {
            threads[i] = thread.create(proc(t: ^thread.Thread) {
                data := cast(^struct{val: ^int, lim: int})t.data
                
                for {
                    if !cas_increment_if_less(data.val, data.lim) {
                        break
                    }
                }
            })
            
            // Pass data
            thread_data := new(struct{val: ^int, lim: int})
            thread_data.val = &value
            thread_data.lim = limit
            threads[i].data = thread_data
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            free(t.data)
            thread.destroy(t)
        }
        
        fmt.printf("Final value: %d (limit was: %d)\n", value, limit)
        
        if value == limit {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 4: Lock-free stack
    // ========================================================================
    fmt.println("--- Test 4: Lock-Free Stack ---")
    fmt.println()
    
    {
        stack: Lock_Free_Stack
        
        // Push values
        for i in 1..=10 {
            stack_push(&stack, i)
        }
        fmt.printf("Pushed %d items\n", stack.pushed)
        
        // Pop all
        sum := 0
        count := 0
        for {
            val, ok := stack_pop(&stack)
            if !ok do break
            sum += val
            count += 1
        }
        
        fmt.printf("Popped %d items, sum = %d (expected: 55)\n", count, sum)
        
        if count == 10 && sum == 55 {
            fmt.println("✓ Test 4 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 4 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Atomic Operations Reference ---")
    fmt.println()
    fmt.println("Basic operations:")
    fmt.println("  atomic_load(&var)          // Read atomically")
    fmt.println("  atomic_store(&var, val)    // Write atomically")
    fmt.println("  atomic_add(&var, delta)    // Add and return old")
    fmt.println("  atomic_sub(&var, delta)    // Sub and return old")
    fmt.println("  atomic_exchange(&var, new) // Swap and return old")
    fmt.println()
    fmt.println("Compare-and-swap:")
    fmt.println("  atomic_compare_exchange_weak(&var, expected, new)")
    fmt.println("  // If var==expected: set var=new, return true")
    fmt.println("  // Else: set expected=var, return false")
    fmt.println()
    fmt.println("Memory ordering (advanced):")
    fmt.println("  _explicit variants allow specifying memory order")
    fmt.println("  .Relaxed, .Acquire, .Release, .Seq_Cst")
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
    fmt.println("Example 40 completed!")
    fmt.println()
    fmt.println("============================================================")
    fmt.println("CONGRATULATIONS!")
    fmt.println("You have completed all 40 examples on POSIX threads and")
    fmt.println("synchronization in Odin. You should now understand:")
    fmt.println("  - Thread creation and lifecycle")
    fmt.println("  - Mutexes, condition variables, semaphores")
    fmt.println("  - Classic concurrency problems")
    fmt.println("  - Thread pools and parallel patterns")
    fmt.println("  - Lock-free programming with atomics")
    fmt.println("============================================================")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Atomic operations are indivisible
    2. Use for simple counters and flags
    3. CAS is the building block of lock-free structures
    4. Lock-free code is hard - prefer mutexes when possible
    5. Memory ordering matters for correctness
    6. Always test thoroughly!
    
    FINAL NOTES:
    ============
    This concludes the 40-example series on POSIX threads and
    synchronization in Odin. Key concepts covered:
    
    - Thread creation, joining, and data passing
    - Mutexes for mutual exclusion
    - Condition variables for signaling
    - Semaphores for resource counting
    - Barriers and wait groups for synchronization
    - Classic problems: philosophers, readers-writers, etc.
    - Thread pools and parallel patterns
    - Atomic operations for lock-free programming
    
    Remember: Concurrent programming is difficult. Always:
    - Design before coding
    - Use the simplest synchronization that works
    - Test extensively
    - Consider race conditions and deadlocks
    - Document your locking strategy
*/
