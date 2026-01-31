/*
============================================================================
Example 50: Thread-Local Storage
============================================================================
Thread-local storage (TLS) provides each thread with its own instance
of a variable. This eliminates the need for synchronization when each
thread works with its own copy.

THE PATTERN:
- Each thread has its own copy of the variable
- No mutex needed (no sharing)
- Useful for per-thread caches, contexts, error codes

ODIN APPROACH:
Odin provides @(thread_local) attribute for global variables.
For dynamic TLS, we implement our own registry.

API COVERED:
- @(thread_local) attribute
- sync.Mutex - Protecting TLS registry
- Thread IDs for identification
- Per-thread data patterns
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

// ============================================================================
// NATIVE THREAD-LOCAL STORAGE
// ============================================================================

// Odin's native thread-local variable
@(thread_local)
thread_local_counter: int

@(thread_local)
thread_local_name: string

// ============================================================================
// DYNAMIC THREAD-LOCAL STORAGE REGISTRY
// ============================================================================

// For cases where we need runtime TLS management
MAX_THREADS :: 16

TLS_Registry :: struct {
    values: [MAX_THREADS]int,
    thread_ids: [MAX_THREADS]^thread.Thread,
    count: int,
    mutex: sync.Mutex,
}

// Get slot for current thread
tls_get_slot :: proc(reg: ^TLS_Registry, t: ^thread.Thread) -> int {
    sync.mutex_lock(&reg.mutex)
    defer sync.mutex_unlock(&reg.mutex)
    
    // Find existing slot
    for i in 0..<reg.count {
        if reg.thread_ids[i] == t {
            return i
        }
    }
    
    // Allocate new slot
    if reg.count < MAX_THREADS {
        slot := reg.count
        reg.thread_ids[slot] = t
        reg.values[slot] = 0
        reg.count += 1
        return slot
    }
    
    return -1  // No slots available
}

// Get value for current thread
tls_get :: proc(reg: ^TLS_Registry, t: ^thread.Thread) -> int {
    slot := tls_get_slot(reg, t)
    if slot < 0 {
        return 0
    }
    
    sync.mutex_lock(&reg.mutex)
    defer sync.mutex_unlock(&reg.mutex)
    return reg.values[slot]
}

// Set value for current thread
tls_set :: proc(reg: ^TLS_Registry, t: ^thread.Thread, value: int) {
    slot := tls_get_slot(reg, t)
    if slot < 0 {
        return
    }
    
    sync.mutex_lock(&reg.mutex)
    reg.values[slot] = value
    sync.mutex_unlock(&reg.mutex)
}

// ============================================================================
// PER-THREAD CONTEXT
// ============================================================================

Thread_Context :: struct {
    id: int,
    name: string,
    operations: int,
    errors: int,
}

@(thread_local)
current_context: Thread_Context

// Set up context for current thread
context_init :: proc(id: int, name: string) {
    current_context.id = id
    current_context.name = name
    current_context.operations = 0
    current_context.errors = 0
}

// Record an operation
context_record_op :: proc() {
    current_context.operations += 1
}

// Record an error
context_record_error :: proc() {
    current_context.errors += 1
}

// Get context
context_get :: proc() -> Thread_Context {
    return current_context
}

// ============================================================================
// TEST 1: NATIVE THREAD-LOCAL VARIABLES
// ============================================================================

Native_TLS_Data :: struct {
    id: int,
    final_count: ^[4]int,
}

native_tls_worker :: proc(t: ^thread.Thread) {
    data := cast(^Native_TLS_Data)t.data
    
    // Each thread has its own counter
    thread_local_counter = 0
    
    for i in 0..<data.id + 5 {
        thread_local_counter += 1
        time.sleep(1 * time.Millisecond)
    }
    
    data.final_count[data.id] = thread_local_counter
    fmt.printf("[Thread %d] Final count: %d\n", data.id, thread_local_counter)
}

// ============================================================================
// TEST 2: PER-THREAD CONTEXT
// ============================================================================

Context_Data :: struct {
    id: int,
    name: string,
    results: ^[4]Thread_Context,
}

context_worker :: proc(t: ^thread.Thread) {
    data := cast(^Context_Data)t.data
    
    // Initialize this thread's context
    context_init(data.id, data.name)
    
    // Simulate operations
    for _ in 0..<data.id + 3 {
        context_record_op()
        time.sleep(2 * time.Millisecond)
    }
    
    // Simulate some errors
    if data.id % 2 == 1 {
        context_record_error()
    }
    
    // Store final context
    data.results[data.id] = context_get()
    
    ctx := context_get()
    fmt.printf("[%s] Ops: %d, Errors: %d\n",
               ctx.name, ctx.operations, ctx.errors)
}

// ============================================================================
// TEST 3: DYNAMIC TLS REGISTRY
// ============================================================================

Registry_Data :: struct {
    registry: ^TLS_Registry,
    id: int,
    thread_ptr: ^thread.Thread,
}

registry_worker :: proc(t: ^thread.Thread) {
    data := cast(^Registry_Data)t.data
    
    // Initialize our slot
    tls_set(data.registry, t, data.id * 100)
    
    // Do some work
    for _ in 0..<5 {
        val := tls_get(data.registry, t)
        tls_set(data.registry, t, val + 1)
        time.sleep(1 * time.Millisecond)
    }
    
    final := tls_get(data.registry, t)
    fmt.printf("[Thread %d] TLS value: %d\n", data.id, final)
}

// ============================================================================
// MAIN - Test thread-local storage
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 50: Thread-Local Storage")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Native Thread-Local Variables ---")
    fmt.println()
    fmt.println("Each thread increments its own counter")
    fmt.println()
    
    {
        final_counts: [4]int
        
        workers: [4]^thread.Thread
        datas: [4]Native_TLS_Data
        
        for i in 0..<4 {
            datas[i] = Native_TLS_Data{
                id = i,
                final_count = &final_counts,
            }
            workers[i] = thread.create(native_tls_worker)
            workers[i].data = &datas[i]
        }
        
        for w in workers {
            thread.start(w)
        }
        
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        
        // Expected: Thread 0 = 5, Thread 1 = 6, Thread 2 = 7, Thread 3 = 8
        expected := [4]int{5, 6, 7, 8}
        
        fmt.println()
        fmt.println("Final counts:", final_counts)
        fmt.println("Expected:", expected)
        
        if final_counts == expected {
            fmt.println("✓ Test 1 PASSED - Each thread had its own counter!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 2: Per-Thread Context ---")
    fmt.println()
    
    {
        results: [4]Thread_Context
        
        names := [4]string{"Alice", "Bob", "Carol", "Dave"}
        
        workers: [4]^thread.Thread
        datas: [4]Context_Data
        
        for i in 0..<4 {
            datas[i] = Context_Data{
                id = i,
                name = names[i],
                results = &results,
            }
            workers[i] = thread.create(context_worker)
            workers[i].data = &datas[i]
        }
        
        for w in workers {
            thread.start(w)
        }
        
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        
        fmt.println()
        fmt.println("Thread contexts:")
        all_correct := true
        for i in 0..<4 {
            ctx := results[i]
            expected_ops := i + 3
            expected_errors := 1 if i % 2 == 1 else 0
            
            fmt.printf("  %s: ops=%d (exp %d), errors=%d (exp %d)\n",
                       ctx.name, ctx.operations, expected_ops,
                       ctx.errors, expected_errors)
            
            if ctx.operations != expected_ops || ctx.errors != expected_errors {
                all_correct = false
            }
        }
        
        if all_correct {
            fmt.println("✓ Test 2 PASSED - Per-thread contexts work!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 3: Dynamic TLS Registry ---")
    fmt.println()
    
    {
        registry: TLS_Registry
        
        workers: [4]^thread.Thread
        datas: [4]Registry_Data
        
        for i in 0..<4 {
            datas[i] = Registry_Data{
                registry = &registry,
                id = i,
            }
            workers[i] = thread.create(registry_worker)
            workers[i].data = &datas[i]
        }
        
        for w in workers {
            thread.start(w)
        }
        
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        
        fmt.println()
        fmt.printf("Registry slots used: %d\n", registry.count)
        
        if registry.count == 4 {
            fmt.println("✓ Test 3 PASSED - Dynamic TLS works!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Thread-Local Storage Pattern ---")
    fmt.println()
    fmt.println("Native TLS in Odin:")
    fmt.println("  @(thread_local)")
    fmt.println("  my_var: int = 0")
    fmt.println()
    fmt.println("Each thread gets its own copy - no synchronization needed!")
    fmt.println()
    fmt.println("Use cases:")
    fmt.println("  - Per-thread error codes (like errno)")
    fmt.println("  - Per-thread caches")
    fmt.println("  - Per-thread contexts (logging, tracing)")
    fmt.println("  - Per-thread random number generators")
    fmt.println()
    fmt.println("Benefits:")
    fmt.println("  - No mutex needed")
    fmt.println("  - No contention")
    fmt.println("  - Fast access")
    fmt.println()
    fmt.println("Limitations:")
    fmt.println("  - Memory per thread")
    fmt.println("  - Only for thread-specific data")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.printf("Tests passed: %d/3\n", tests_passed)
    if tests_passed == 3 {
        fmt.println("✓ All tests PASSED!")
    } else {
        fmt.println("✗ Some tests FAILED!")
    }
    fmt.println()
    fmt.println("Example 50 completed!")
    
    fmt.println()
    fmt.println("============================================================")
    fmt.println("CONGRATULATIONS!")
    fmt.println("You have completed all 50 examples on POSIX threads and")
    fmt.println("synchronization in Odin. You should now understand:")
    fmt.println("  - Thread creation and lifecycle")
    fmt.println("  - Mutexes, condition variables, semaphores")
    fmt.println("  - Classic concurrency problems and solutions")
    fmt.println("  - Thread pools and parallel patterns")
    fmt.println("  - Lock-free programming with atomics")
    fmt.println("  - Advanced synchronization primitives")
    fmt.println("============================================================")
}
