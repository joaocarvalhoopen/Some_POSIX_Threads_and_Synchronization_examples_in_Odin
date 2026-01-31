/*
    Example 08: Polymorphic Data - Advanced Data Passing
    =====================================================
    
    This example explores all the polymorphic data passing variants
    available in Odin's thread library.
    
    KEY CONCEPTS:
    -------------
    1. create_and_start_with_poly_data() - 1 parameter
    2. create_and_start_with_poly_data2() - 2 parameters
    3. create_and_start_with_poly_data3() - 3 parameters
    4. create_and_start_with_poly_data4() - 4 parameters
    5. run_with_poly_data() variants - Fire and forget
    
    WHY POLYMORPHIC DATA?
    ---------------------
    - Type-safe: No manual casting required
    - Value semantics: Data is COPIED into the thread
    - No lifetime issues: Original data can go out of scope
    - Clean API: No rawptr manipulation
    
    SIZE LIMITS:
    ------------
    Total size of all parameters must be <= sizeof(rawptr) * 8
    On 64-bit systems: 8 * 8 = 64 bytes maximum
*/

package main

import "core:fmt"
import "core:thread"
import "core:time"
import "core:sync"
import "core:math"

// Test results storage
Results :: struct {
    test1_result: int,
    test2_result: int,
    test3_result: int,
    test4_result: int,
    mutex:        sync.Mutex,
}

g_results: Results

// ============================================================================
// TEST 1: Single polymorphic parameter
// ============================================================================
Point :: struct {
    x: f32,
    y: f32,
}

compute_distance :: proc(point: Point) {
    // Compute distance from origin
    distance := math.sqrt(point.x * point.x + point.y * point.y)
    fmt.printf("[compute_distance] Point(%.2f, %.2f) -> Distance: %.2f\n",
               point.x, point.y, distance)
    
    sync.mutex_lock(&g_results.mutex)
    g_results.test1_result = int(distance * 100)  // Store scaled result
    sync.mutex_unlock(&g_results.mutex)
}

// ============================================================================
// TEST 2: Two polymorphic parameters
// ============================================================================
add_values :: proc(a: int, b: int) {
    result := a + b
    fmt.printf("[add_values] %d + %d = %d\n", a, b, result)
    
    sync.mutex_lock(&g_results.mutex)
    g_results.test2_result = result
    sync.mutex_unlock(&g_results.mutex)
}

// ============================================================================
// TEST 3: Three polymorphic parameters
// ============================================================================
compute_weighted_avg :: proc(val1: f64, val2: f64, weight: f64) {
    result := val1 * weight + val2 * (1.0 - weight)
    fmt.printf("[compute_weighted_avg] %.2f * %.2f + %.2f * %.2f = %.2f\n",
               val1, weight, val2, 1.0 - weight, result)
    
    sync.mutex_lock(&g_results.mutex)
    g_results.test3_result = int(result * 100)  // Store scaled result
    sync.mutex_unlock(&g_results.mutex)
}

// ============================================================================
// TEST 4: Four polymorphic parameters
// ============================================================================
compute_rectangle :: proc(x: i32, y: i32, width: i32, height: i32) {
    area := width * height
    perimeter := 2 * (width + height)
    fmt.printf("[compute_rectangle] Rect at (%d,%d) size %dx%d\n",
               x, y, width, height)
    fmt.printf("  Area: %d, Perimeter: %d\n", area, perimeter)
    
    sync.mutex_lock(&g_results.mutex)
    g_results.test4_result = int(area)
    sync.mutex_unlock(&g_results.mutex)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 08: Polymorphic Data - Advanced Data Passing")
    fmt.println("============================================================")
    fmt.println()
    
    g_results = Results{}
    
    tests_passed := 0
    total_tests := 4
    
    // ========================================================================
    // TEST 1: Single polymorphic parameter
    // ========================================================================
    fmt.println("--- Test 1: create_and_start_with_poly_data (1 param) ---")
    fmt.println()
    
    {
        point := Point{x = 3.0, y = 4.0}  // Distance should be 5.0
        
        // The point is COPIED into the thread
        t := thread.create_and_start_with_poly_data(point, compute_distance)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        thread.join(t)
        thread.destroy(t)
        
        // Distance of (3,4) from origin = 5, scaled by 100 = 500
        if g_results.test1_result == 500 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.printf("✗ Test 1 FAILED (got %d, expected 500)\n", g_results.test1_result)
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Two polymorphic parameters
    // ========================================================================
    fmt.println("--- Test 2: create_and_start_with_poly_data2 (2 params) ---")
    fmt.println()
    
    {
        a := 15
        b := 27
        
        // Both values are copied
        t := thread.create_and_start_with_poly_data2(a, b, add_values)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        thread.join(t)
        thread.destroy(t)
        
        if g_results.test2_result == 42 {  // 15 + 27 = 42
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.printf("✗ Test 2 FAILED (got %d, expected 42)\n", g_results.test2_result)
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Three polymorphic parameters
    // ========================================================================
    fmt.println("--- Test 3: create_and_start_with_poly_data3 (3 params) ---")
    fmt.println()
    
    {
        val1 := 10.0
        val2 := 20.0
        weight := 0.3  // Result: 10*0.3 + 20*0.7 = 3 + 14 = 17
        
        t := thread.create_and_start_with_poly_data3(val1, val2, weight, compute_weighted_avg)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        thread.join(t)
        thread.destroy(t)
        
        // 17 * 100 = 1700
        if g_results.test3_result == 1700 {
            fmt.println("✓ Test 3 PASSED")
            tests_passed += 1
        } else {
            fmt.printf("✗ Test 3 FAILED (got %d, expected 1700)\n", g_results.test3_result)
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 4: Four polymorphic parameters
    // ========================================================================
    fmt.println("--- Test 4: create_and_start_with_poly_data4 (4 params) ---")
    fmt.println()
    
    {
        x: i32 = 10
        y: i32 = 20
        width: i32 = 15
        height: i32 = 8
        
        t := thread.create_and_start_with_poly_data4(x, y, width, height, compute_rectangle)
        if t == nil {
            fmt.println("ERROR: Failed to create thread")
            return
        }
        
        thread.join(t)
        thread.destroy(t)
        
        // Area = 15 * 8 = 120
        if g_results.test4_result == 120 {
            fmt.println("✓ Test 4 PASSED")
            tests_passed += 1
        } else {
            fmt.printf("✗ Test 4 FAILED (got %d, expected 120)\n", g_results.test4_result)
        }
    }
    fmt.println()
    
    // ========================================================================
    // BONUS: Demonstrating run_with_poly_data (fire and forget)
    // ========================================================================
    fmt.println("--- Bonus: run_with_poly_data (fire and forget) ---")
    fmt.println()
    
    {
        print_message :: proc(id: int) {
            fmt.printf("[fire_and_forget] Message from thread with ID: %d\n", id)
        }
        
        // Fire and forget - we don't wait for this
        thread.run_with_poly_data(12345, print_message)
        
        // Sleep briefly to let the thread print
        time.sleep(50 * time.Millisecond)
        
        fmt.println("(run_with_poly_data doesn't return a joinable thread)")
    }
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
    fmt.println("SIZE INFORMATION:")
    fmt.println("-----------------")
    fmt.printf("  sizeof(Point): %d bytes\n", size_of(Point))
    fmt.printf("  sizeof(int): %d bytes\n", size_of(int))
    fmt.printf("  sizeof(f64): %d bytes\n", size_of(f64))
    fmt.printf("  sizeof(i32): %d bytes\n", size_of(i32))
    fmt.printf("  Max poly data size: %d bytes (8 * sizeof(rawptr))\n", 8 * size_of(rawptr))
    
    fmt.println()
    fmt.println("Example 08 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 08: Polymorphic Data - Advanced Data Passing
    ============================================================
    
    --- Test 1: create_and_start_with_poly_data (1 param) ---
    
    [compute_distance] Point(3.00, 4.00) -> Distance: 5.00
    ✓ Test 1 PASSED
    
    --- Test 2: create_and_start_with_poly_data2 (2 params) ---
    
    [add_values] 15 + 27 = 42
    ✓ Test 2 PASSED
    
    --- Test 3: create_and_start_with_poly_data3 (3 params) ---
    
    [compute_weighted_avg] 10.00 * 0.30 + 20.00 * 0.70 = 17.00
    ✓ Test 3 PASSED
    
    --- Test 4: create_and_start_with_poly_data4 (4 params) ---
    
    [compute_rectangle] Rect at (10,20) size 15x8
      Area: 120, Perimeter: 46
    ✓ Test 4 PASSED
    
    --- Bonus: run_with_poly_data (fire and forget) ---
    
    [fire_and_forget] Message from thread with ID: 12345
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 4/4
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. Polymorphic data provides type-safe parameter passing
    2. Data is COPIED - no lifetime concerns
    3. Up to 4 parameters with poly_data2/3/4 variants
    4. Total size limit: 64 bytes on 64-bit systems
    5. run_with_poly_data: Fire-and-forget version
    6. Use for simple data that fits in the size limit
    7. For larger data, use pointers with proper synchronization
*/
