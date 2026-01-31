/*
    Example 35: Parallel Map - Parallel Map Over Slices
    =====================================================
    
    This example implements a parallel map operation that applies
    a function to each element of a slice in parallel.
    
    KEY CONCEPTS:
    -------------
    1. Map operation: f(x) for each x in input
    2. Parallel execution with thread pool
    3. In-place and copy variants
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"

// ============================================================================
// PARALLEL MAP IMPLEMENTATION
// ============================================================================
Map_Chunk :: struct($T: typeid, $R: typeid) {
    input:    []T,
    output:   []R,
    start_i:  int,
    end_i:    int,
    map_fn:   proc(T) -> R,
}

map_worker :: proc($T: typeid, $R: typeid) -> proc(thread.Task) {
    return proc(task: thread.Task) {
        data := cast(^Map_Chunk(T, R))task.data
        
        for i in data.start_i..<data.end_i {
            data.output[i] = data.map_fn(data.input[i])
        }
    }
}

// Parallel map: applies fn to each element
parallel_map :: proc(
    $T: typeid,
    $R: typeid,
    input: []T,
    output: []R,
    fn: proc(T) -> R,
    num_threads: int,
) {
    if len(input) == 0 do return
    assert(len(input) == len(output))
    
    actual_threads := min(num_threads, len(input))
    
    chunks := make([]Map_Chunk(T, R), actual_threads)
    defer delete(chunks)
    
    chunk_size := len(input) / actual_threads
    remainder := len(input) % actual_threads
    
    current := 0
    for i in 0..<actual_threads {
        size := chunk_size
        if i < remainder do size += 1
        
        chunks[i] = Map_Chunk(T, R){
            input   = input,
            output  = output,
            start_i = current,
            end_i   = current + size,
            map_fn  = fn,
        }
        current += size
    }
    
    pool: thread.Pool
    thread.pool_init(&pool, context.allocator, actual_threads)
    defer thread.pool_destroy(&pool)
    
    worker := map_worker(T, R)
    for i in 0..<actual_threads {
        thread.pool_add_task(&pool, context.allocator, worker, &chunks[i])
    }
    
    thread.pool_start(&pool)
    thread.pool_finish(&pool)
}

// Simple in-place map variant
Simple_Map_Chunk :: struct {
    data:    []int,
    start_i: int,
    end_i:   int,
    fn:      proc(int) -> int,
}

simple_map_worker :: proc(task: thread.Task) {
    chunk := cast(^Simple_Map_Chunk)task.data
    
    for i in chunk.start_i..<chunk.end_i {
        chunk.data[i] = chunk.fn(chunk.data[i])
    }
}

parallel_map_inplace :: proc(
    data: []int,
    fn: proc(int) -> int,
    num_threads: int,
) {
    if len(data) == 0 do return
    
    actual := min(num_threads, len(data))
    
    chunks := make([]Simple_Map_Chunk, actual)
    defer delete(chunks)
    
    chunk_size := len(data) / actual
    remainder := len(data) % actual
    
    current := 0
    for i in 0..<actual {
        size := chunk_size
        if i < remainder do size += 1
        
        chunks[i] = Simple_Map_Chunk{
            data    = data,
            start_i = current,
            end_i   = current + size,
            fn      = fn,
        }
        current += size
    }
    
    pool: thread.Pool
    thread.pool_init(&pool, context.allocator, actual)
    defer thread.pool_destroy(&pool)
    
    for i in 0..<actual {
        thread.pool_add_task(&pool, context.allocator, simple_map_worker, &chunks[i])
    }
    
    thread.pool_start(&pool)
    thread.pool_finish(&pool)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 35: Parallel Map - Parallel Map Over Slices")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Simple in-place map
    // ========================================================================
    fmt.println("--- Test 1: In-Place Map (x -> x*2) ---")
    fmt.println()
    
    {
        SIZE :: 16
        data: [SIZE]int
        for i in 0..<SIZE {
            data[i] = i + 1
        }
        
        fmt.print("Before: ")
        for i in 0..<8 { fmt.printf("%d ", data[i]) }
        fmt.println("...")
        
        double :: proc(x: int) -> int { return x * 2 }
        parallel_map_inplace(data[:], double, 4)
        
        fmt.print("After:  ")
        for i in 0..<8 { fmt.printf("%d ", data[i]) }
        fmt.println("...")
        
        // Verify
        all_correct := true
        for i in 0..<SIZE {
            expected := (i + 1) * 2
            if data[i] != expected do all_correct = false
        }
        
        if all_correct {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Map with output array
    // ========================================================================
    fmt.println("--- Test 2: Map to Output Array (x -> x^2) ---")
    fmt.println()
    
    {
        SIZE :: 12
        input: [SIZE]int
        output: [SIZE]int
        
        for i in 0..<SIZE {
            input[i] = i + 1
        }
        
        square :: proc(x: int) -> int { return x * x }
        parallel_map(int, int, input[:], output[:], square, 3)
        
        fmt.println("Input -> Output:")
        for i in 0..<6 {
            fmt.printf("  %d -> %d\n", input[i], output[i])
        }
        fmt.println("  ...")
        
        all_correct := true
        for i in 0..<SIZE {
            if output[i] != input[i] * input[i] do all_correct = false
        }
        
        if all_correct {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Map with different output type
    // ========================================================================
    fmt.println("--- Test 3: Map with Type Conversion (int -> f64) ---")
    fmt.println()
    
    {
        SIZE :: 8
        input: [SIZE]int
        output: [SIZE]f64
        
        for i in 0..<SIZE {
            input[i] = (i + 1) * 10
        }
        
        to_fahrenheit :: proc(c: int) -> f64 {
            return f64(c) * 9.0 / 5.0 + 32.0
        }
        parallel_map(int, f64, input[:], output[:], to_fahrenheit, 2)
        
        fmt.println("Celsius -> Fahrenheit:")
        for i in 0..<SIZE {
            fmt.printf("  %d°C -> %.1f°F\n", input[i], output[i])
        }
        
        // Verify first and last
        expected_first := f64(input[0]) * 9.0 / 5.0 + 32.0
        expected_last := f64(input[SIZE-1]) * 9.0 / 5.0 + 32.0
        
        if abs(output[0] - expected_first) < 0.01 && 
           abs(output[SIZE-1] - expected_last) < 0.01 {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Parallel Map Pattern ---")
    fmt.println()
    fmt.println("In-place: parallel_map_inplace(data, fn, threads)")
    fmt.println("  Modifies data in place")
    fmt.println()
    fmt.println("With output: parallel_map(T, R, in, out, fn, threads)")
    fmt.println("  Maps input to output (can change type)")
    fmt.println()
    fmt.println("How it works:")
    fmt.println("  1. Divide array into chunks")
    fmt.println("  2. Each thread maps its chunk")
    fmt.println("  3. No synchronization needed (independent elements)")
    fmt.println()
    fmt.println("When to use:")
    fmt.println("  - Independent element transformations")
    fmt.println("  - Large arrays with CPU-intensive transforms")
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
    fmt.println("Example 35 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Map applies function to each element
    2. Parallel map divides work across threads
    3. No synchronization needed for independent elements
    4. Can map in-place or to separate output
    5. Type conversion possible (int -> f64)
    6. Ideal for element-wise transformations
*/
