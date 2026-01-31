/*
    Example 29: Bank Transfer - Multi-Account Transfers
    =====================================================
    
    This example shows how to safely transfer money between
    multiple bank accounts without deadlocks or race conditions.
    
    THE CHALLENGE:
    --------------
    - Multiple threads making transfers concurrently
    - Each transfer involves two accounts
    - Must avoid: race conditions, deadlocks, lost updates
    
    SOLUTION:
    ---------
    - Resource ordering: always lock lower account ID first
    - This prevents circular wait (deadlock condition)
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"
import "core:math/rand"

// ============================================================================
// BANK ACCOUNT
// ============================================================================
Account :: struct {
    id:      int,
    balance: int,
    mutex:   sync.Mutex,
}

Bank :: struct {
    accounts:       [NUM_ACCOUNTS]Account,
    total_transfers: int,
    failed_transfers: int,
    mutex:          sync.Mutex,
}

NUM_ACCOUNTS :: 5
INITIAL_BALANCE :: 1000

bank_init :: proc(bank: ^Bank) {
    for i in 0..<NUM_ACCOUNTS {
        bank.accounts[i].id = i
        bank.accounts[i].balance = INITIAL_BALANCE
    }
    bank.total_transfers = 0
    bank.failed_transfers = 0
}

bank_total_balance :: proc(bank: ^Bank) -> int {
    total := 0
    for &acc in bank.accounts {
        sync.mutex_lock(&acc.mutex)
        total += acc.balance
        sync.mutex_unlock(&acc.mutex)
    }
    return total
}

// Safe transfer with resource ordering
bank_transfer :: proc(bank: ^Bank, from_id, to_id, amount: int) -> bool {
    if from_id == to_id do return false
    if amount <= 0 do return false
    
    // Always lock lower ID first to prevent deadlock
    first := min(from_id, to_id)
    second := max(from_id, to_id)
    
    sync.mutex_lock(&bank.accounts[first].mutex)
    sync.mutex_lock(&bank.accounts[second].mutex)
    defer sync.mutex_unlock(&bank.accounts[second].mutex)
    defer sync.mutex_unlock(&bank.accounts[first].mutex)
    
    from_acc := &bank.accounts[from_id]
    to_acc := &bank.accounts[to_id]
    
    if from_acc.balance < amount {
        sync.mutex_lock(&bank.mutex)
        bank.failed_transfers += 1
        sync.mutex_unlock(&bank.mutex)
        return false
    }
    
    from_acc.balance -= amount
    to_acc.balance += amount
    
    sync.mutex_lock(&bank.mutex)
    bank.total_transfers += 1
    sync.mutex_unlock(&bank.mutex)
    
    return true
}

// ============================================================================
// TRANSFER WORKER
// ============================================================================
Transfer_Data :: struct {
    bank:       ^Bank,
    id:         int,
    transfers:  int,
    successful: int,
}

transfer_worker :: proc(t: ^thread.Thread) {
    data := cast(^Transfer_Data)t.data
    
    for i in 0..<data.transfers {
        from_id := int(rand.int31_max(i32(NUM_ACCOUNTS)))
        to_id := int(rand.int31_max(i32(NUM_ACCOUNTS)))
        amount := int(rand.int31_max(100)) + 1
        
        if from_id == to_id {
            to_id = (to_id + 1) % NUM_ACCOUNTS
        }
        
        success := bank_transfer(data.bank, from_id, to_id, amount)
        if success {
            data.successful += 1
            fmt.printf("[Worker %d] Transfer $%d: Account %d -> Account %d\n",
                       data.id, amount, from_id, to_id)
        }
        
        time.sleep(5 * time.Millisecond)
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 29: Bank Transfer - Multi-Account Transfers")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Conservation of money
    // ========================================================================
    fmt.println("--- Test 1: Conservation of Money ---")
    fmt.println()
    
    {
        bank: Bank
        bank_init(&bank)
        
        initial_total := bank_total_balance(&bank)
        fmt.printf("Initial total: $%d (%d accounts x $%d)\n",
                   initial_total, NUM_ACCOUNTS, INITIAL_BALANCE)
        fmt.println()
        
        NUM_WORKERS :: 4
        TRANSFERS_PER_WORKER :: 10
        
        worker_data: [NUM_WORKERS]Transfer_Data
        threads: [NUM_WORKERS]^thread.Thread
        
        for i in 0..<NUM_WORKERS {
            worker_data[i] = Transfer_Data{
                bank      = &bank,
                id        = i + 1,
                transfers = TRANSFERS_PER_WORKER,
            }
            threads[i] = thread.create(transfer_worker)
            threads[i].data = &worker_data[i]
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        final_total := bank_total_balance(&bank)
        
        fmt.println()
        fmt.println("Account balances:")
        for acc in bank.accounts {
            fmt.printf("  Account %d: $%d\n", acc.id, acc.balance)
        }
        
        fmt.printf("\nFinal total: $%d\n", final_total)
        fmt.printf("Transfers completed: %d\n", bank.total_transfers)
        fmt.printf("Transfers failed (insufficient funds): %d\n", bank.failed_transfers)
        
        if final_total == initial_total {
            fmt.println("✓ Test 1 PASSED - Money conserved!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED - Money not conserved!")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Deadlock prevention
    // ========================================================================
    fmt.println("--- Test 2: Deadlock Prevention (Stress Test) ---")
    fmt.println()
    
    {
        bank: Bank
        bank_init(&bank)
        
        fmt.println("Running 8 workers with 20 transfers each...")
        fmt.println("(Testing for deadlocks with resource ordering)")
        
        NUM_WORKERS :: 8
        TRANSFERS_PER_WORKER :: 20
        
        worker_data: [NUM_WORKERS]Transfer_Data
        threads: [NUM_WORKERS]^thread.Thread
        
        for i in 0..<NUM_WORKERS {
            worker_data[i] = Transfer_Data{
                bank      = &bank,
                id        = i + 1,
                transfers = TRANSFERS_PER_WORKER,
            }
            threads[i] = thread.create(transfer_worker)
            threads[i].data = &worker_data[i]
            thread.start(threads[i])
        }
        
        // Set a timeout
        start := time.now()
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        elapsed := time.diff(start, time.now())
        
        total_attempted := NUM_WORKERS * TRANSFERS_PER_WORKER
        total_completed := bank.total_transfers + bank.failed_transfers
        
        fmt.printf("\nCompleted in %v\n", elapsed)
        fmt.printf("Transfers attempted: %d\n", total_attempted)
        fmt.printf("Transfers processed: %d\n", total_completed)
        
        if total_completed == total_attempted {
            fmt.println("✓ Test 2 PASSED - No deadlocks!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED - Some transfers stuck!")
        }
    }
    fmt.println()
    
    // ========================================================================
    // EXPLANATION
    // ========================================================================
    fmt.println("--- Deadlock Prevention with Resource Ordering ---")
    fmt.println()
    fmt.println("The Problem:")
    fmt.println("  Thread A: lock(acc1), lock(acc2)")
    fmt.println("  Thread B: lock(acc2), lock(acc1)")
    fmt.println("  -> Deadlock if A holds acc1, B holds acc2")
    fmt.println()
    fmt.println("The Solution:")
    fmt.println("  Always lock in consistent order (e.g., lower ID first)")
    fmt.println("  Thread A: lock(acc1), lock(acc2)")
    fmt.println("  Thread B: lock(acc1), lock(acc2)  // Same order!")
    fmt.println("  -> No circular wait possible")
    fmt.println()
    fmt.println("Key Points:")
    fmt.println("  - Define a total ordering on resources")
    fmt.println("  - All threads acquire locks in that order")
    fmt.println("  - Release order doesn't matter")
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
    fmt.println("Example 29 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Lock ordering prevents deadlocks
    2. Always acquire multiple locks in consistent order
    3. Total money is conserved (atomic transfers)
    4. Handle insufficient funds gracefully
    5. Resource ordering is simple and effective
    6. Works for any number of accounts/resources
*/
