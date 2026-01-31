/*
============================================================================
Example 48: Phaser - Flexible Barrier Synchronization
============================================================================
A phaser is a more flexible barrier that supports:
- Dynamic thread arrival/departure
- Tiered phases
- Arrival without waiting
- Termination detection

THE PATTERN:
- Threads register with the phaser
- arrive_and_await_advance(): Wait for all to complete phase
- arrive_and_deregister(): Leave without future participation
- arrive(): Arrive but don't wait (for one-way sync)

This is like a cyclic barrier but with more features.

API COVERED:
- sync.Mutex - Phase state protection
- sync.Cond - Phase advancement signaling
- Dynamic party registration
- Phase numbering and tracking
============================================================================
*/

package main

import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

// ============================================================================
// PHASER IMPLEMENTATION
// ============================================================================

Phaser :: struct {
    parties: int,           // Registered parties
    arrived: int,           // Parties arrived this phase
    phase: int,             // Current phase number
    terminated: bool,       // Phaser has been terminated
    
    mutex: sync.Mutex,
    advance: sync.Cond,
}

// Register a new party
phaser_register :: proc(p: ^Phaser) {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    p.parties += 1
}

// Bulk register parties
phaser_bulk_register :: proc(p: ^Phaser, count: int) {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    p.parties += count
}

// Arrive and wait for others (returns new phase number)
phaser_arrive_and_await :: proc(p: ^Phaser) -> int {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    
    if p.terminated {
        return -1
    }
    
    current_phase := p.phase
    p.arrived += 1
    
    if p.arrived >= p.parties {
        // All arrived, advance phase
        p.phase += 1
        p.arrived = 0
        
        // Check for termination (no parties left)
        if p.parties == 0 {
            p.terminated = true
        }
        
        sync.cond_broadcast(&p.advance)
    } else {
        // Wait for phase to advance
        for p.phase == current_phase && !p.terminated {
            sync.cond_wait(&p.advance, &p.mutex)
        }
    }
    
    return p.phase
}

// Arrive but don't wait (allows async notification)
phaser_arrive :: proc(p: ^Phaser) {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    
    if p.terminated {
        return
    }
    
    p.arrived += 1
    
    if p.arrived >= p.parties {
        p.phase += 1
        p.arrived = 0
        sync.cond_broadcast(&p.advance)
    }
}

// Arrive and deregister (leave the phaser)
phaser_arrive_and_deregister :: proc(p: ^Phaser) {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    
    if p.terminated {
        return
    }
    
    p.arrived += 1
    p.parties -= 1
    
    if p.arrived >= p.parties {
        p.phase += 1
        p.arrived = 0
        
        if p.parties == 0 {
            p.terminated = true
        }
        
        sync.cond_broadcast(&p.advance)
    }
}

// Wait for phase advance without arriving
phaser_await_advance :: proc(p: ^Phaser, phase: int) {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    
    for p.phase <= phase && !p.terminated {
        sync.cond_wait(&p.advance, &p.mutex)
    }
}

// Get current phase
phaser_get_phase :: proc(p: ^Phaser) -> int {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    return p.phase
}

// Get registered parties
phaser_get_parties :: proc(p: ^Phaser) -> int {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    return p.parties
}

// Check if terminated
phaser_is_terminated :: proc(p: ^Phaser) -> bool {
    sync.mutex_lock(&p.mutex)
    defer sync.mutex_unlock(&p.mutex)
    return p.terminated
}

// ============================================================================
// TEST 1: BASIC PHASED EXECUTION
// ============================================================================

Phased_Data :: struct {
    phaser: ^Phaser,
    id: int,
    phases: int,
}

phased_worker :: proc(t: ^thread.Thread) {
    data := cast(^Phased_Data)t.data
    
    for p in 0..<data.phases {
        fmt.printf("[Worker %d] Executing phase %d\n", data.id, p)
        time.sleep(time.Duration(10 + data.id * 5) * time.Millisecond)
        
        new_phase := phaser_arrive_and_await(data.phaser)
        fmt.printf("[Worker %d] Phase %d complete, now at phase %d\n",
                   data.id, p, new_phase)
    }
}

// ============================================================================
// TEST 2: DYNAMIC DEREGISTRATION
// ============================================================================

Dynamic_Data :: struct {
    phaser: ^Phaser,
    id: int,
    work_phases: int,  // How many phases before leaving
}

dynamic_worker :: proc(t: ^thread.Thread) {
    data := cast(^Dynamic_Data)t.data
    
    for p in 0..<data.work_phases {
        fmt.printf("[Worker %d] Phase %d\n", data.id, p)
        time.sleep(20 * time.Millisecond)
        
        if p == data.work_phases - 1 {
            // Last phase, deregister
            fmt.printf("[Worker %d] Deregistering after phase %d\n", data.id, p)
            phaser_arrive_and_deregister(data.phaser)
        } else {
            phaser_arrive_and_await(data.phaser)
        }
    }
    
    fmt.printf("[Worker %d] Exited\n", data.id)
}

// ============================================================================
// TEST 3: ARRIVE WITHOUT WAITING
// ============================================================================

Producer_Phaser_Data :: struct {
    phaser: ^Phaser,
    batches: int,
    produced: ^int,
}

producer_phaser :: proc(t: ^thread.Thread) {
    data := cast(^Producer_Phaser_Data)t.data
    
    for b in 0..<data.batches {
        data.produced^ += 10
        fmt.printf("[Producer] Batch %d ready (total: %d)\n", b, data.produced^)
        
        // Signal without waiting (fire and forget)
        phaser_arrive(data.phaser)
        
        time.sleep(30 * time.Millisecond)
    }
    
    // Deregister when done
    phaser_arrive_and_deregister(data.phaser)
}

Consumer_Phaser_Data :: struct {
    phaser: ^Phaser,
    consumed: ^int,
    produced: ^int,
}

consumer_phaser :: proc(t: ^thread.Thread) {
    data := cast(^Consumer_Phaser_Data)t.data
    
    for !phaser_is_terminated(data.phaser) {
        current := phaser_get_phase(data.phaser)
        
        // Wait for next batch
        phaser_await_advance(data.phaser, current)
        
        if phaser_is_terminated(data.phaser) {
            break
        }
        
        // Consume what's available
        data.consumed^ = data.produced^
        fmt.printf("[Consumer] Consumed up to %d\n", data.consumed^)
    }
    
    fmt.println("[Consumer] Phaser terminated, exiting")
}

// ============================================================================
// MAIN - Test phaser
// ============================================================================

main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 48: Phaser - Flexible Barrier")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    
    // ========================================================================
    fmt.println("--- Test 1: Basic Phased Execution ---")
    fmt.println()
    
    {
        phaser: Phaser
        phaser_bulk_register(&phaser, 3)
        
        workers: [3]^thread.Thread
        datas: [3]Phased_Data
        
        for i in 0..<3 {
            datas[i] = Phased_Data{
                phaser = &phaser,
                id = i,
                phases = 3,
            }
            workers[i] = thread.create(phased_worker)
            workers[i].data = &datas[i]
        }
        
        for w in workers {
            thread.start(w)
        }
        
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        
        final_phase := phaser_get_phase(&phaser)
        fmt.println()
        fmt.printf("Final phase: %d (expected: 3)\n", final_phase)
        
        if final_phase == 3 {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 2: Dynamic Deregistration ---")
    fmt.println()
    fmt.println("Workers leave at different phases:")
    fmt.println("  Worker 0: 2 phases, Worker 1: 3 phases, Worker 2: 4 phases")
    fmt.println()
    
    {
        phaser: Phaser
        phaser_bulk_register(&phaser, 3)
        
        workers: [3]^thread.Thread
        datas: [3]Dynamic_Data
        
        work_counts := [3]int{2, 3, 4}
        
        for i in 0..<3 {
            datas[i] = Dynamic_Data{
                phaser = &phaser,
                id = i,
                work_phases = work_counts[i],
            }
            workers[i] = thread.create(dynamic_worker)
            workers[i].data = &datas[i]
        }
        
        for w in workers {
            thread.start(w)
        }
        
        for w in workers {
            thread.join(w)
            thread.destroy(w)
        }
        
        is_term := phaser_is_terminated(&phaser)
        parties := phaser_get_parties(&phaser)
        
        fmt.println()
        fmt.printf("Terminated: %v, Parties remaining: %d\n", is_term, parties)
        
        if is_term && parties == 0 {
            fmt.println("✓ Test 2 PASSED - All workers deregistered!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    fmt.println("--- Test 3: Arrive Without Waiting ---")
    fmt.println()
    
    {
        phaser: Phaser
        phaser_register(&phaser)  // Just the producer
        
        produced := 0
        consumed := 0
        
        p_data := Producer_Phaser_Data{
            phaser = &phaser,
            batches = 3,
            produced = &produced,
        }
        
        c_data := Consumer_Phaser_Data{
            phaser = &phaser,
            consumed = &consumed,
            produced = &produced,
        }
        
        producer := thread.create(producer_phaser)
        producer.data = &p_data
        
        consumer := thread.create(consumer_phaser)
        consumer.data = &c_data
        
        thread.start(producer)
        thread.start(consumer)
        
        thread.join(producer)
        thread.join(consumer)
        
        thread.destroy(producer)
        thread.destroy(consumer)
        
        fmt.println()
        fmt.printf("Produced: %d, Consumed: %d\n", produced, consumed)
        
        if produced == 30 && consumed > 0 {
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
    fmt.println("--- Phaser Pattern ---")
    fmt.println()
    fmt.println("vs Cyclic Barrier:")
    fmt.println("  - Phaser: Dynamic registration/deregistration")
    fmt.println("  - Barrier: Fixed number of parties")
    fmt.println()
    fmt.println("Operations:")
    fmt.println("  - arrive_and_await(): Standard barrier behavior")
    fmt.println("  - arrive(): Fire-and-forget notification")
    fmt.println("  - arrive_and_deregister(): Leave the phaser")
    fmt.println("  - await_advance(): Wait without arriving")
    fmt.println()
    fmt.println("Use cases:")
    fmt.println("  - Tasks that finish at different times")
    fmt.println("  - Tiered/hierarchical synchronization")
    fmt.println("  - Graceful shutdown coordination")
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
    fmt.println("Example 48 completed!")
}
