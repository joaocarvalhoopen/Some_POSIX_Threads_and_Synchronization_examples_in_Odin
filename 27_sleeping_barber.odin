/*
    Example 27: Sleeping Barber Problem
    =====================================
    
    A classic synchronization problem involving a barbershop with:
    - One barber
    - N waiting chairs
    - Customers arrive randomly
    
    THE PROBLEM:
    ------------
    - Barber sleeps when no customers
    - Customer wakes barber if sleeping
    - Customer waits if barber busy and chairs available
    - Customer leaves if no chairs available
    
    SYNCHRONIZATION:
    ----------------
    - Semaphore for waiting customers
    - Semaphore for barber ready
    - Mutex for seat count
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"
import "core:math/rand"

WAITING_CHAIRS :: 3
NUM_CUSTOMERS :: 8
HAIRCUT_TIME :: 40 * time.Millisecond

// ============================================================================
// BARBERSHOP STATE
// ============================================================================
Barbershop :: struct {
    // Semaphores
    customers:   sync.Sema,  // Customers waiting (starts at 0)
    barber_ready: sync.Sema,  // Barber is ready (starts at 0)
    
    // Mutex for shared state
    mutex:       sync.Mutex,
    
    // State
    waiting:         int,    // Customers in waiting room
    served:          int,    // Total customers served
    turned_away:     int,    // Customers who left
    shop_open:       bool,   // Is shop open?
}

shop_init :: proc(shop: ^Barbershop) {
    shop.shop_open = true
    shop.waiting = 0
    shop.served = 0
    shop.turned_away = 0
}

// ============================================================================
// BARBER THREAD
// ============================================================================
barber_proc :: proc(t: ^thread.Thread) {
    shop := cast(^Barbershop)t.data
    
    for {
        sync.mutex_lock(&shop.mutex)
        open := shop.shop_open
        waiting := shop.waiting
        sync.mutex_unlock(&shop.mutex)
        
        // Check if we should close
        if !open && waiting == 0 {
            fmt.println("[Barber] Shop closed, going home")
            break
        }
        
        if waiting == 0 && open {
            fmt.println("[Barber] No customers, sleeping...")
        }
        
        // Wait for a customer (blocking)
        if !sync.sema_wait_with_timeout(&shop.customers, 100 * time.Millisecond) {
            continue  // Check again
        }
        
        // Customer arrived
        sync.mutex_lock(&shop.mutex)
        shop.waiting -= 1
        sync.mutex_unlock(&shop.mutex)
        
        // Signal that barber is ready
        sync.sema_post(&shop.barber_ready)
        
        // Give haircut
        fmt.println("[Barber] Cutting hair...")
        time.sleep(HAIRCUT_TIME)
        
        sync.mutex_lock(&shop.mutex)
        shop.served += 1
        fmt.printf("[Barber] Done! (served: %d)\n", shop.served)
        sync.mutex_unlock(&shop.mutex)
    }
}

// ============================================================================
// CUSTOMER THREAD
// ============================================================================
Customer_Data :: struct {
    shop:      ^Barbershop,
    id:        int,
    got_haircut: bool,
}

customer_proc :: proc(t: ^thread.Thread) {
    data := cast(^Customer_Data)t.data
    shop := data.shop
    
    // Random arrival delay
    time.sleep(time.Duration(rand.int31_max(60)) * time.Millisecond)
    
    sync.mutex_lock(&shop.mutex)
    
    if !shop.shop_open {
        sync.mutex_unlock(&shop.mutex)
        fmt.printf("[Customer %d] Shop is closed!\n", data.id)
        return
    }
    
    if shop.waiting < WAITING_CHAIRS {
        shop.waiting += 1
        fmt.printf("[Customer %d] Waiting (waiting: %d/%d)\n",
                   data.id, shop.waiting, WAITING_CHAIRS)
        sync.mutex_unlock(&shop.mutex)
        
        // Wake up barber
        sync.sema_post(&shop.customers)
        
        // Wait for barber to be ready
        sync.sema_wait(&shop.barber_ready)
        
        // Getting haircut
        fmt.printf("[Customer %d] Getting haircut!\n", data.id)
        data.got_haircut = true
    } else {
        shop.turned_away += 1
        fmt.printf("[Customer %d] No seats, leaving! (turned away: %d)\n",
                   data.id, shop.turned_away)
        sync.mutex_unlock(&shop.mutex)
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 27: Sleeping Barber Problem")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Normal operation
    // ========================================================================
    fmt.println("--- Test 1: Normal Barbershop Operation ---")
    fmt.printf("Waiting chairs: %d, Customers: %d\n", WAITING_CHAIRS, NUM_CUSTOMERS)
    fmt.println()
    
    {
        shop: Barbershop
        shop_init(&shop)
        
        customer_data: [NUM_CUSTOMERS]Customer_Data
        customer_threads: [NUM_CUSTOMERS]^thread.Thread
        
        // Start barber
        barber := thread.create(barber_proc)
        barber.data = &shop
        thread.start(barber)
        
        // Start customers
        for i in 0..<NUM_CUSTOMERS {
            customer_data[i] = Customer_Data{
                shop = &shop,
                id   = i + 1,
            }
            customer_threads[i] = thread.create(customer_proc)
            customer_threads[i].data = &customer_data[i]
            thread.start(customer_threads[i])
        }
        
        // Wait for all customers
        for t in customer_threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        // Close shop
        sync.mutex_lock(&shop.mutex)
        shop.shop_open = false
        sync.mutex_unlock(&shop.mutex)
        
        // Wait for barber to finish
        thread.join(barber)
        thread.destroy(barber)
        
        // Verify
        haircuts := 0
        for cd in customer_data {
            if cd.got_haircut do haircuts += 1
        }
        
        fmt.printf("\nResults:\n")
        fmt.printf("  Haircuts given: %d\n", shop.served)
        fmt.printf("  Customers served: %d\n", haircuts)
        fmt.printf("  Turned away: %d\n", shop.turned_away)
        fmt.printf("  Total accounted: %d (expected: %d)\n",
                   haircuts + shop.turned_away, NUM_CUSTOMERS)
        
        if haircuts + shop.turned_away == NUM_CUSTOMERS && haircuts == shop.served {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: All customers get served (slow arrival)
    // ========================================================================
    fmt.println("--- Test 2: Slow Arrival (All Served) ---")
    fmt.println()
    
    {
        Slow_Customer :: struct {
            shop: ^Barbershop,
            id:   int,
            served: bool,
        }
        
        slow_customer_proc :: proc(t: ^thread.Thread) {
            data := cast(^Slow_Customer)t.data
            shop := data.shop
            
            sync.mutex_lock(&shop.mutex)
            shop.waiting += 1
            fmt.printf("[Customer %d] Arrived (waiting: %d)\n", data.id, shop.waiting)
            sync.mutex_unlock(&shop.mutex)
            
            sync.sema_post(&shop.customers)
            sync.sema_wait(&shop.barber_ready)
            
            data.served = true
            fmt.printf("[Customer %d] Got haircut!\n", data.id)
        }
        
        shop: Barbershop
        shop_init(&shop)
        
        // Start barber
        barber := thread.create(barber_proc)
        barber.data = &shop
        thread.start(barber)
        
        // Send customers one at a time
        NUM_SLOW :: 4
        customer_data: [NUM_SLOW]Slow_Customer
        threads: [NUM_SLOW]^thread.Thread
        
        for i in 0..<NUM_SLOW {
            customer_data[i] = Slow_Customer{shop = &shop, id = i + 1}
            threads[i] = thread.create(slow_customer_proc)
            threads[i].data = &customer_data[i]
            thread.start(threads[i])
            
            // Wait for haircut to complete before next customer
            time.sleep(HAIRCUT_TIME + 30 * time.Millisecond)
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        // Close shop
        sync.mutex_lock(&shop.mutex)
        shop.shop_open = false
        sync.mutex_unlock(&shop.mutex)
        
        thread.join(barber)
        thread.destroy(barber)
        
        served_count := 0
        for cd in customer_data {
            if cd.served do served_count += 1
        }
        
        fmt.printf("\nAll %d customers served: %v\n", NUM_SLOW, served_count == NUM_SLOW)
        
        if served_count == NUM_SLOW {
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
    fmt.println("--- Sleeping Barber Pattern ---")
    fmt.println()
    fmt.println("Components:")
    fmt.println("  - customers semaphore: tracks waiting customers")
    fmt.println("  - barber_ready semaphore: signals barber available")
    fmt.println("  - mutex: protects waiting count")
    fmt.println()
    fmt.println("Barber:")
    fmt.println("  1. Wait on customers semaphore (sleep if 0)")
    fmt.println("  2. Decrement waiting count")
    fmt.println("  3. Signal barber_ready")
    fmt.println("  4. Give haircut")
    fmt.println()
    fmt.println("Customer:")
    fmt.println("  1. Lock mutex, check waiting < chairs")
    fmt.println("  2. If room: increment waiting, unlock, post customers")
    fmt.println("  3. Wait on barber_ready")
    fmt.println("  4. Get haircut")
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
    fmt.println("Example 27 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Two semaphores coordinate barber and customers
    2. Mutex protects shared waiting count
    3. Barber sleeps (waits) when no customers
    4. Customer wakes barber by posting to semaphore
    5. Limited waiting room = bounded buffer pattern
    6. Shows producer-consumer with limited capacity
*/
