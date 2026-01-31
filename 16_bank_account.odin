/*
    Example 16: Bank Account - Real-World Synchronization Example
    ==============================================================
    
    This example implements a thread-safe bank account system with
    deposits, withdrawals, and transfers - a classic concurrency example.
    
    KEY CONCEPTS:
    -------------
    1. Thread-safe deposit and withdrawal
    2. Atomic balance checking
    3. Transfer between accounts
    4. Avoiding deadlock with lock ordering
    5. Transaction logging
    
    THE CHALLENGE:
    --------------
    Bank operations must be:
    - Atomic: Partial completion must not happen
    - Consistent: Balance must always be valid
    - Isolated: Concurrent operations must not interfere
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// BANK ACCOUNT
// ============================================================================
Bank_Account :: struct {
    id:           int,
    name:         string,
    balance:      int,
    mutex:        sync.Mutex,
    transactions: int,  // Count of successful transactions
}

// Initialize a new account
account_init :: proc(acc: ^Bank_Account, id: int, name: string, initial_balance: int) {
    acc.id = id
    acc.name = name
    acc.balance = initial_balance
    acc.transactions = 0
}

// Deposit money (always succeeds)
account_deposit :: proc(acc: ^Bank_Account, amount: int) -> bool {
    if amount <= 0 do return false
    
    if sync.guard(&acc.mutex) {
        acc.balance += amount
        acc.transactions += 1
        return true
    }
    return false
}

// Withdraw money (fails if insufficient funds)
account_withdraw :: proc(acc: ^Bank_Account, amount: int) -> bool {
    if amount <= 0 do return false
    
    if sync.guard(&acc.mutex) {
        if acc.balance >= amount {
            acc.balance -= amount
            acc.transactions += 1
            return true
        }
        return false  // Insufficient funds
    }
    return false
}

// Get current balance
account_get_balance :: proc(acc: ^Bank_Account) -> int {
    if sync.guard(&acc.mutex) {
        return acc.balance
    }
    return 0
}

// Get account info
account_get_info :: proc(acc: ^Bank_Account) -> (balance: int, transactions: int) {
    if sync.guard(&acc.mutex) {
        return acc.balance, acc.transactions
    }
    return 0, 0
}

// ============================================================================
// TRANSFER BETWEEN ACCOUNTS
// ============================================================================
/*
    Transfer requires locking BOTH accounts atomically.
    
    PROBLEM: Deadlock risk!
    
    Thread 1: transfer(A, B) - locks A, tries to lock B
    Thread 2: transfer(B, A) - locks B, tries to lock A
    → DEADLOCK! Both threads waiting for each other.
    
    SOLUTION: Always lock in a consistent order (by account ID)
    
    Thread 1: transfer(A, B) - locks A first (lower ID), then B
    Thread 2: transfer(B, A) - locks A first (lower ID), then B
    → No deadlock! Same order.
*/
account_transfer :: proc(from, to: ^Bank_Account, amount: int) -> bool {
    if amount <= 0 do return false
    if from == to do return false
    
    // Lock in consistent order (by ID) to avoid deadlock
    first, second: ^Bank_Account
    if from.id < to.id {
        first = from
        second = to
    } else {
        first = to
        second = from
    }
    
    // Lock both accounts
    sync.mutex_lock(&first.mutex)
    sync.mutex_lock(&second.mutex)
    defer sync.mutex_unlock(&first.mutex)
    defer sync.mutex_unlock(&second.mutex)
    
    // Check sufficient funds
    if from.balance < amount {
        return false
    }
    
    // Perform transfer
    from.balance -= amount
    to.balance += amount
    from.transactions += 1
    to.transactions += 1
    
    return true
}

// ============================================================================
// THREAD WORKERS
// ============================================================================
Deposit_Work :: struct {
    account: ^Bank_Account,
    amount:  int,
    count:   int,
}

Withdrawal_Work :: struct {
    account: ^Bank_Account,
    amount:  int,
    count:   int,
    success: int,  // Count of successful withdrawals
}

Transfer_Work :: struct {
    from:    ^Bank_Account,
    to:      ^Bank_Account,
    amount:  int,
    count:   int,
    success: int,
}

deposit_worker :: proc(t: ^thread.Thread) {
    work := cast(^Deposit_Work)t.data
    
    for _ in 0..<work.count {
        account_deposit(work.account, work.amount)
        thread.yield()
    }
}

withdrawal_worker :: proc(t: ^thread.Thread) {
    work := cast(^Withdrawal_Work)t.data
    
    for _ in 0..<work.count {
        if account_withdraw(work.account, work.amount) {
            sync.atomic_add(&work.success, 1)
        }
        thread.yield()
    }
}

transfer_worker :: proc(t: ^thread.Thread) {
    work := cast(^Transfer_Work)t.data
    
    for _ in 0..<work.count {
        if account_transfer(work.from, work.to, work.amount) {
            sync.atomic_add(&work.success, 1)
        }
        thread.yield()
    }
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 16: Bank Account - Thread-Safe Banking Operations")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Concurrent Deposits
    // ========================================================================
    fmt.println("--- Test 1: Concurrent Deposits ---")
    fmt.println()
    
    {
        account: Bank_Account
        account_init(&account, 1, "Savings", 0)
        
        // 4 threads, each deposits $10, 100 times
        DEPOSIT_AMOUNT :: 10
        DEPOSIT_COUNT :: 100
        
        works: [4]Deposit_Work
        threads: [4]^thread.Thread
        
        for i in 0..<4 {
            works[i] = Deposit_Work{
                account = &account,
                amount  = DEPOSIT_AMOUNT,
                count   = DEPOSIT_COUNT,
            }
            threads[i] = thread.create(deposit_worker)
            threads[i].data = &works[i]
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        expected := 4 * DEPOSIT_AMOUNT * DEPOSIT_COUNT
        balance, txns := account_get_info(&account)
        
        fmt.printf("Final balance: $%d (expected: $%d)\n", balance, expected)
        fmt.printf("Transactions: %d\n", txns)
        
        if balance == expected {
            fmt.println("✓ Test 1 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Deposits and Withdrawals
    // ========================================================================
    fmt.println("--- Test 2: Concurrent Deposits and Withdrawals ---")
    fmt.println()
    
    {
        account: Bank_Account
        account_init(&account, 1, "Checking", 1000)  // Start with $1000
        
        initial := account.balance
        
        // 2 depositors: $5 × 100 = $500 each = $1000 total
        // 2 withdrawers: $3 × 100 = $300 each (if successful)
        
        dep_works: [2]Deposit_Work
        with_works: [2]Withdrawal_Work
        dep_threads: [2]^thread.Thread
        with_threads: [2]^thread.Thread
        
        for i in 0..<2 {
            dep_works[i] = Deposit_Work{&account, 5, 100}
            dep_threads[i] = thread.create(deposit_worker)
            dep_threads[i].data = &dep_works[i]
            
            with_works[i] = Withdrawal_Work{&account, 3, 100, 0}
            with_threads[i] = thread.create(withdrawal_worker)
            with_threads[i].data = &with_works[i]
        }
        
        // Start all threads
        for t in dep_threads do thread.start(t)
        for t in with_threads do thread.start(t)
        
        // Wait for completion
        for t in dep_threads {
            thread.join(t)
            thread.destroy(t)
        }
        for t in with_threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        total_deposits := 2 * 5 * 100
        total_withdrawals := (with_works[0].success + with_works[1].success) * 3
        expected := initial + total_deposits - total_withdrawals
        balance := account_get_balance(&account)
        
        fmt.printf("Initial: $%d\n", initial)
        fmt.printf("Deposits: +$%d\n", total_deposits)
        fmt.printf("Withdrawals: -$%d (%d successful)\n", 
                   total_withdrawals, with_works[0].success + with_works[1].success)
        fmt.printf("Final: $%d (expected: $%d)\n", balance, expected)
        
        if balance == expected && balance >= 0 {
            fmt.println("✓ Test 2 PASSED")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Transfers Between Accounts
    // ========================================================================
    fmt.println("--- Test 3: Concurrent Transfers (Deadlock Prevention) ---")
    fmt.println()
    
    {
        account_a: Bank_Account
        account_b: Bank_Account
        account_init(&account_a, 1, "Account A", 5000)
        account_init(&account_b, 2, "Account B", 5000)
        
        initial_total := account_a.balance + account_b.balance
        
        // Transfer A→B and B→A simultaneously
        work_ab := Transfer_Work{&account_a, &account_b, 10, 100, 0}
        work_ba := Transfer_Work{&account_b, &account_a, 10, 100, 0}
        
        t_ab := thread.create(transfer_worker)
        t_ab.data = &work_ab
        
        t_ba := thread.create(transfer_worker)
        t_ba.data = &work_ba
        
        thread.start(t_ab)
        thread.start(t_ba)
        
        thread.join(t_ab)
        thread.join(t_ba)
        
        thread.destroy(t_ab)
        thread.destroy(t_ba)
        
        bal_a := account_get_balance(&account_a)
        bal_b := account_get_balance(&account_b)
        final_total := bal_a + bal_b
        
        fmt.printf("Account A: $%d\n", bal_a)
        fmt.printf("Account B: $%d\n", bal_b)
        fmt.printf("Total: $%d (initial: $%d)\n", final_total, initial_total)
        fmt.printf("A→B transfers: %d successful\n", work_ab.success)
        fmt.printf("B→A transfers: %d successful\n", work_ba.success)
        
        // Total money in system should be unchanged
        if final_total == initial_total && bal_a >= 0 && bal_b >= 0 {
            fmt.println("✓ Test 3 PASSED - No deadlock, money conserved!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // DEADLOCK PREVENTION EXPLANATION
    // ========================================================================
    fmt.println("--- Deadlock Prevention Strategy ---")
    fmt.println()
    fmt.println("Problem: Transfer needs to lock TWO accounts")
    fmt.println()
    fmt.println("Deadlock scenario:")
    fmt.println("  Thread 1: transfer(A,B) - locks A, waits for B")
    fmt.println("  Thread 2: transfer(B,A) - locks B, waits for A")
    fmt.println("  → Both threads stuck forever!")
    fmt.println()
    fmt.println("Solution: Always lock accounts in ID order")
    fmt.println("  Thread 1: transfer(A,B) - locks A(id=1), then B(id=2)")
    fmt.println("  Thread 2: transfer(B,A) - locks A(id=1), then B(id=2)")
    fmt.println("  → Same order, no deadlock!")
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
    fmt.println("Example 16 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Use mutex to protect account state
    2. Check balance INSIDE the lock (check-then-act)
    3. For multi-account operations, lock ALL accounts
    4. Prevent deadlock by locking in consistent order
    5. Money must be conserved (total stays constant)
    6. Guards provide automatic unlock on any exit path
*/
