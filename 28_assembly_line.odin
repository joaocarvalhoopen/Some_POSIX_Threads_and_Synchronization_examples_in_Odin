/*
============================================================================
Example 28: Assembly Line Workers Problem
============================================================================
This is a classic synchronization problem (originally known by another name)
demonstrating coordinated resource sharing among multiple workers.

THE PROBLEM:
- An assembly line needs 3 components to build a product: A, B, and C
- There are 3 workers, each has infinite supply of ONE component:
  - Worker 1 has component A
  - Worker 2 has component B  
  - Worker 3 has component C
- A supplier puts TWO random components on the table
- The worker who has the THIRD component can complete assembly

SYNCHRONIZATION CHALLENGE:
- Workers must wait until the right components are available
- Only one worker can assemble at a time
- The supplier waits until assembly is complete before providing more

This demonstrates semaphore coordination for exclusive resource matching.

API COVERED:
- sync.Sema - Semaphores for signaling
- sync.Mutex - Protecting shared state
- sync.sema_wait() - Wait on semaphore
- sync.sema_post() - Signal semaphore
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"
import "core:math/rand"

// ============================================================================
// ASSEMBLY LINE STATE
// ============================================================================

Component :: enum {
    A,  // e.g., chassis
    B,  // e.g., engine
    C,  // e.g., wheels
}

Assembly_Line :: struct {
    // Semaphores to signal each worker type
    // Worker with A waits on sema_bc (when B and C are on table)
    // Worker with B waits on sema_ac (when A and C are on table)
    // Worker with C waits on sema_ab (when A and B are on table)
    sema_bc: sync.Sema,  // Signals worker who has A
    sema_ac: sync.Sema,  // Signals worker who has B
    sema_ab: sync.Sema,  // Signals worker who has C
    
    // Supplier waits for assembly to complete
    done: sync.Sema,
    
    // Statistics
    mutex: sync.Mutex,
    assemblies_by_worker: [3]int,
    total_assemblies: int,
    running: bool,
}

// ============================================================================
// SUPPLIER - Provides two components at a time
// ============================================================================

supplier_proc :: proc(t: ^thread.Thread) {
    line := cast(^Assembly_Line)t.data
    
    combinations := [?][2]Component{
        {.A, .B},  // Worker with C can assemble
        {.A, .C},  // Worker with B can assemble
        {.B, .C},  // Worker with A can assemble
    }
    
    for i in 0..<10 {
        // Random combination
        combo := combinations[rand.int31() % 3]
        
        fmt.printf("[Supplier] Providing components %v and %v\n", combo[0], combo[1])
        
        // Signal the appropriate worker based on what's missing
        if combo[0] == .A && combo[1] == .B {
            // A and B on table, signal worker with C
            sync.sema_post(&line.sema_ab)
        } else if combo[0] == .A && combo[1] == .C {
            // A and C on table, signal worker with B
            sync.sema_post(&line.sema_ac)
        } else {
            // B and C on table, signal worker with A
            sync.sema_post(&line.sema_bc)
        }
        
        // Wait for assembly to complete
        sync.sema_wait(&line.done)
        
        time.sleep(10 * time.Millisecond)
    }
    
    // Signal shutdown
    sync.mutex_lock(&line.mutex)
    line.running = false
    sync.mutex_unlock(&line.mutex)
    
    // Wake up all workers so they can exit
    sync.sema_post(&line.sema_ab)
    sync.sema_post(&line.sema_ac)
    sync.sema_post(&line.sema_bc)
}

// ============================================================================
// WORKERS - Each has one component type
// ============================================================================

// Worker with component A (waits for B and C)
worker_a_proc :: proc(t: ^thread.Thread) {
    line := cast(^Assembly_Line)t.data
    
    for {
        // Wait for B and C to be on table
        sync.sema_wait(&line.sema_bc)
        
        sync.mutex_lock(&line.mutex)
        if !line.running {
            sync.mutex_unlock(&line.mutex)
            break
        }
        
        // Assemble the product
        line.assemblies_by_worker[0] += 1
        line.total_assemblies += 1
        fmt.printf("[Worker A] Assembled product #%d (adding component A)\n",
                   line.total_assemblies)
        sync.mutex_unlock(&line.mutex)
        
        // Signal completion
        sync.sema_post(&line.done)
    }
}

// Worker with component B (waits for A and C)
worker_b_proc :: proc(t: ^thread.Thread) {
    line := cast(^Assembly_Line)t.data
    
    for {
        // Wait for A and C to be on table
        sync.sema_wait(&line.sema_ac)
        
        sync.mutex_lock(&line.mutex)
        if !line.running {
            sync.mutex_unlock(&line.mutex)
            break
        }
        
        // Assemble the product
        line.assemblies_by_worker[1] += 1
        line.total_assemblies += 1
        fmt.printf("[Worker B] Assembled product #%d (adding component B)\n",
                   line.total_assemblies)
        sync.mutex_unlock(&line.mutex)
        
        // Signal completion
        sync.sema_post(&line.done)
    }
}

// Worker with component C (waits for A and B)
worker_c_proc :: proc(t: ^thread.Thread) {
    line := cast(^Assembly_Line)t.data
    
    for {
        // Wait for A and B to be on table
        sync.sema_wait(&line.sema_ab)
        
        sync.mutex_lock(&line.mutex)
        if !line.running {
            sync.mutex_unlock(&line.mutex)
            break
        }
        
        // Assemble the product
        line.assemblies_by_worker[2] += 1
        line.total_assemblies += 1
        fmt.printf("[Worker C] Assembled product #%d (adding component C)\n",
                   line.total_assemblies)
        sync.mutex_unlock(&line.mutex)
        
        // Signal completion
        sync.sema_post(&line.done)
    }
}

// ============================================================================
// MAIN - Test the assembly line
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 28: Assembly Line Workers Problem")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Assembly Line Coordination ---")
    fmt.println()
    fmt.println("Setup:")
    fmt.println("  - Supplier provides 2 of 3 components (A, B, C)")
    fmt.println("  - Worker with missing component completes assembly")
    fmt.println("  - 10 products will be assembled")
    fmt.println()
    
    {
        line: Assembly_Line
        line.running = true
        
        // Create threads
        supplier := thread.create(supplier_proc)
        supplier.data = &line
        
        worker_a := thread.create(worker_a_proc)
        worker_a.data = &line
        
        worker_b := thread.create(worker_b_proc)
        worker_b.data = &line
        
        worker_c := thread.create(worker_c_proc)
        worker_c.data = &line
        
        // Start all threads
        thread.start(supplier)
        thread.start(worker_a)
        thread.start(worker_b)
        thread.start(worker_c)
        
        // Wait for completion
        thread.join(supplier)
        thread.join(worker_a)
        thread.join(worker_b)
        thread.join(worker_c)
        
        thread.destroy(supplier)
        thread.destroy(worker_a)
        thread.destroy(worker_b)
        thread.destroy(worker_c)
        
        fmt.println()
        fmt.println("Results:")
        fmt.printf("  Total assemblies: %d\n", line.total_assemblies)
        fmt.printf("  By Worker A: %d\n", line.assemblies_by_worker[0])
        fmt.printf("  By Worker B: %d\n", line.assemblies_by_worker[1])
        fmt.printf("  By Worker C: %d\n", line.assemblies_by_worker[2])
        
        sum := line.assemblies_by_worker[0] + line.assemblies_by_worker[1] + 
               line.assemblies_by_worker[2]
        
        if line.total_assemblies == 10 && sum == 10 {
            fmt.println("✓ Test 1 PASSED - All products assembled correctly!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Assembly Line Pattern ---")
    fmt.println()
    fmt.println("Key concepts:")
    fmt.println("  1. Each worker can only complete assembly when specific")
    fmt.println("     components are available")
    fmt.println("  2. Semaphores signal which worker should proceed")
    fmt.println("  3. Only one assembly happens at a time")
    fmt.println("  4. Supplier waits for completion before providing more")
    fmt.println()
    fmt.println("Semaphore mapping:")
    fmt.println("  - sema_bc: Signals 'Worker A' (B and C on table)")
    fmt.println("  - sema_ac: Signals 'Worker B' (A and C on table)")
    fmt.println("  - sema_ab: Signals 'Worker C' (A and B on table)")
    fmt.println()
    
    // ========================================================================
    // RESULTS
    // ========================================================================
    fmt.println("============================================================")
    fmt.println("TEST RESULTS")
    fmt.println("============================================================")
    fmt.printf("Tests passed: %d/1\n", tests_passed)
    if tests_passed == 1 {
        fmt.println("✓ All tests PASSED!")
    } else {
        fmt.println("✗ Some tests FAILED!")
    }
    fmt.println()
    fmt.println("Example 28 completed!")
}
