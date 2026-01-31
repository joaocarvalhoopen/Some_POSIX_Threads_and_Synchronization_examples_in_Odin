/*
    Example 12: Recursive Mutex - Reentrant Locking
    =================================================
    
    This example demonstrates sync.Recursive_Mutex, which allows the same
    thread to lock the mutex multiple times without deadlock.
    
    KEY CONCEPTS:
    -------------
    1. sync.Recursive_Mutex - Mutex that allows reentry
    2. Same thread can lock multiple times
    3. Must unlock the same number of times as locked
    4. Use cases: recursive functions, nested method calls
    
    THE PROBLEM: REGULAR MUTEX IN RECURSIVE CODE
    ---------------------------------------------
    With a regular Mutex, if a thread that holds the lock tries to lock
    again, it will DEADLOCK (wait forever for itself to release).
    
    Example:
    ```
    recursive_func :: proc(mutex: ^Mutex, n: int) {
        mutex_lock(mutex)      // First call: locks
        if n > 0 {
            recursive_func(mutex, n-1)  // DEADLOCK! Already locked!
        }
        mutex_unlock(mutex)
    }
    ```
    
    THE SOLUTION: RECURSIVE MUTEX
    -----------------------------
    A Recursive_Mutex tracks the owning thread and a recursion count.
    The same thread can lock multiple times - each lock increments the count.
    Each unlock decrements the count. The mutex is only truly released
    when the count reaches zero.
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// EXAMPLE: Recursive data structure with mutex
// ============================================================================
Tree_Node :: struct {
    value:    int,
    children: [dynamic]^Tree_Node,
    mutex:    sync.Recursive_Mutex,
}

// Recursive function that needs to hold the lock through recursion
sum_tree :: proc(node: ^Tree_Node) -> int {
    if node == nil do return 0
    
    // Lock this node - with recursive mutex, nested calls are OK
    sync.recursive_mutex_lock(&node.mutex)
    defer sync.recursive_mutex_unlock(&node.mutex)
    
    total := node.value
    
    // Recursively sum children (they might share the same mutex in practice)
    for child in node.children {
        total += sum_tree(child)
    }
    
    return total
}

// ============================================================================
// EXAMPLE: Method chaining with locks
// ============================================================================
Counter :: struct {
    value: int,
    mutex: sync.Recursive_Mutex,
}

// These methods might call each other - recursive mutex prevents deadlock
counter_add :: proc(c: ^Counter, n: int) -> ^Counter {
    sync.recursive_mutex_lock(&c.mutex)
    defer sync.recursive_mutex_unlock(&c.mutex)
    c.value += n
    return c
}

counter_double :: proc(c: ^Counter) -> ^Counter {
    sync.recursive_mutex_lock(&c.mutex)
    defer sync.recursive_mutex_unlock(&c.mutex)
    // This calls counter_add while we hold the lock!
    // With regular mutex, this would DEADLOCK
    counter_add(c, c.value)
    return c
}

counter_get :: proc(c: ^Counter) -> int {
    sync.recursive_mutex_lock(&c.mutex)
    defer sync.recursive_mutex_unlock(&c.mutex)
    return c.value
}

// ============================================================================
// DEMONSTRATION: Recursive depth counting
// ============================================================================
Depth_Counter :: struct {
    max_depth: int,
    mutex:     sync.Recursive_Mutex,
}

recursive_descent :: proc(dc: ^Depth_Counter, depth: int) {
    if depth <= 0 do return
    
    sync.recursive_mutex_lock(&dc.mutex)
    defer sync.recursive_mutex_unlock(&dc.mutex)
    
    if depth > dc.max_depth {
        dc.max_depth = depth
    }
    
    // Recursively descend while holding the lock
    recursive_descent(dc, depth - 1)
}

// ============================================================================
// Thread procedure demonstrating concurrent access
// ============================================================================
counter_worker :: proc(t: ^thread.Thread) {
    c := cast(^Counter)t.data
    
    for _ in 0..<100 {
        // Simple operations that acquire the recursive lock
        counter_add(c, 1)
        thread.yield()
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 12: Recursive Mutex - Reentrant Locking")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Recursive function with lock
    // ========================================================================
    fmt.println("--- Test 1: Recursive Function with Lock ---")
    fmt.println()
    
    {
        dc := Depth_Counter{max_depth = 0}
        
        fmt.println("Calling recursive_descent with depth 5...")
        fmt.println("(Each level locks the recursive mutex)")
        
        recursive_descent(&dc, 5)
        
        fmt.printf("Maximum depth reached: %d\n", dc.max_depth)
        
        if dc.max_depth == 5 {
            fmt.println("✓ Test 1 PASSED - Recursive locking worked!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Method chaining with nested locks
    // ========================================================================
    fmt.println("--- Test 2: Method Chaining with Nested Locks ---")
    fmt.println()
    
    {
        c := Counter{value = 5}
        
        fmt.printf("Initial value: %d\n", counter_get(&c))
        
        // double() calls add() internally - both lock the same mutex!
        // add(5) -> value = 10, then double -> add(10) -> value = 20
        counter_double(&c)
        
        fmt.printf("After double: %d\n", counter_get(&c))
        
        if counter_get(&c) == 10 {
            fmt.println("✓ Test 2 PASSED - Nested locking worked!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Concurrent access with recursive operations
    // ========================================================================
    fmt.println("--- Test 3: Concurrent Recursive Operations ---")
    fmt.println()
    
    {
        c := Counter{value = 0}
        threads: [4]^thread.Thread
        
        for i in 0..<4 {
            threads[i] = thread.create(counter_worker)
            threads[i].data = &c
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        // Each thread does 100 iterations, each adding 1
        // Expected: 4 * 100 = 400
        
        final_value := counter_get(&c)
        fmt.printf("Final value: %d (expected: 400)\n", final_value)
        
        if final_value == 400 {
            fmt.println("✓ Test 3 PASSED - No deadlock with concurrent recursive ops!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // COMPARISON: Mutex vs Recursive_Mutex
    // ========================================================================
    fmt.println("--- Regular Mutex vs Recursive Mutex ---")
    fmt.println()
    fmt.println("Regular Mutex:")
    fmt.println("  - Single lock/unlock per thread")
    fmt.println("  - DEADLOCKS if same thread locks twice")
    fmt.println("  - Faster (no ownership tracking)")
    fmt.println("  - Prefer when possible")
    fmt.println()
    fmt.println("Recursive Mutex:")
    fmt.println("  - Same thread can lock multiple times")
    fmt.println("  - Must unlock same number of times")
    fmt.println("  - Slight overhead (tracks owner + count)")
    fmt.println("  - Use for recursive functions or method chaining")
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
    fmt.println("Example 12 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 12: Recursive Mutex - Reentrant Locking
    ============================================================
    
    --- Test 1: Recursive Function with Lock ---
    
    Calling recursive_descent with depth 5...
    Maximum depth reached: 5
    ✓ Test 1 PASSED - Recursive locking worked!
    
    --- Test 2: Method Chaining with Nested Locks ---
    
    Initial value: 5
    After double: 10
    ✓ Test 2 PASSED - Nested locking worked!
    
    --- Test 3: Concurrent Recursive Operations ---
    
    Final value: ...
    ✓ Test 3 PASSED - No deadlock with concurrent recursive ops!
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 3/3
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. Recursive_Mutex allows same thread to lock multiple times
    2. Must unlock exactly as many times as locked
    3. Use for recursive functions that need to hold a lock
    4. Use for method chaining where methods call each other
    5. Has slight overhead - prefer regular Mutex when possible
    6. sync.recursive_mutex_guard() provides automatic cleanup
*/
