/*
    Example 10: Mutex Guard - RAII-Style Automatic Unlocking
    =========================================================
    
    This example demonstrates the mutex_guard() pattern, which uses Odin's
    deferred execution to automatically unlock a mutex when leaving scope.
    
    KEY CONCEPTS:
    -------------
    1. sync.mutex_guard() - Lock with automatic unlock
    2. sync.guard() - Shorthand alias for mutex_guard
    3. Why guards are safer than manual lock/unlock
    4. Using guards with if statements
    5. Common patterns for critical sections
    
    THE PROBLEM WITH MANUAL UNLOCKING:
    ----------------------------------
    - Easy to forget to unlock (causes deadlock)
    - Multiple exit paths (return, break, error handling)
    - Exceptions/panics may skip unlock
    
    THE SOLUTION: GUARD PATTERN
    ---------------------------
    sync.mutex_guard() uses Odin's @(deferred_in) attribute to automatically
    call mutex_unlock() when the scope exits, regardless of HOW it exits.
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// SHARED DATA STRUCTURES
// ============================================================================
Account :: struct {
    balance: int,
    mutex:   sync.Mutex,
    name:    string,
}

// ============================================================================
// BAD: Manual lock/unlock (error-prone)
// ============================================================================
// This shows what NOT to do - easy to forget unlock!
withdraw_unsafe :: proc(account: ^Account, amount: int) -> bool {
    sync.mutex_lock(&account.mutex)
    
    if account.balance < amount {
        // OOPS! Forgot to unlock before returning!
        // This causes DEADLOCK - no other thread can ever access this account!
        // sync.mutex_unlock(&account.mutex)  // <- Forgot this!
        return false
    }
    
    account.balance -= amount
    sync.mutex_unlock(&account.mutex)
    return true
}

// ============================================================================
// GOOD: Using mutex_guard (automatic unlock)
// ============================================================================
// The mutex is automatically unlocked when the if block exits
withdraw_safe :: proc(account: ^Account, amount: int) -> bool {
    // mutex_guard() locks the mutex AND schedules unlock for scope exit
    // It always returns true, so we can use it in an if statement
    if sync.mutex_guard(&account.mutex) {
        // ================================================================
        // CRITICAL SECTION
        // ================================================================
        // The mutex is locked here
        
        if account.balance < amount {
            // Even if we return here, the mutex is automatically unlocked!
            return false
        }
        
        account.balance -= amount
        return true
        
        // Mutex is automatically unlocked when we leave this if block
        // ================================================================
    }
    
    // This line is never reached (guard always returns true)
    return false
}

// ============================================================================
// Alternative: Using sync.guard (same as mutex_guard)
// ============================================================================
deposit_safe :: proc(account: ^Account, amount: int) {
    // sync.guard is a shorthand that works with any lockable type
    if sync.guard(&account.mutex) {
        account.balance += amount
        fmt.printf("[deposit_safe] Deposited %d, new balance: %d\n",
                   amount, account.balance)
    }
    // Mutex automatically unlocked here
}

// ============================================================================
// Thread procedures
// ============================================================================
withdrawal_worker :: proc(t: ^thread.Thread) {
    account := cast(^Account)t.data
    amount := t.user_index  // Amount to withdraw
    
    for _ in 0..<100 {
        if withdraw_safe(account, amount) {
            // Withdrawal successful
        }
        thread.yield()
    }
}

deposit_worker :: proc(t: ^thread.Thread) {
    account := cast(^Account)t.data
    amount := t.user_index
    
    for _ in 0..<100 {
        deposit_safe(account, amount)
        thread.yield()
    }
}

// ============================================================================
// DEMONSTRATION: Nested guards (different mutexes)
// ============================================================================
// You can hold multiple locks simultaneously (but beware of deadlock!)
transfer :: proc(from, to: ^Account, amount: int) -> bool {
    // Lock 'from' account first
    if sync.guard(&from.mutex) {
        if from.balance < amount {
            return false  // 'from' mutex auto-unlocks here
        }
        
        // Lock 'to' account while still holding 'from' lock
        if sync.guard(&to.mutex) {
            from.balance -= amount
            to.balance += amount
            fmt.printf("[transfer] %s -> %s: $%d\n", from.name, to.name, amount)
            return true
            // 'to' mutex auto-unlocks here
        }
        // 'from' mutex auto-unlocks here
    }
    return false
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 10: Mutex Guard - Automatic Unlocking")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 2
    
    // ========================================================================
    // TEST 1: Safe concurrent withdrawals and deposits
    // ========================================================================
    fmt.println("--- Test 1: Safe Concurrent Operations with Guards ---")
    fmt.println()
    
    {
        account := Account{
            balance = 10000,
            name    = "Savings",
        }
        
        initial_balance := account.balance
        
        // Create threads: 2 deposit, 2 withdraw
        threads: [4]^thread.Thread
        
        // Depositors (add 50 each, 100 times = +5000 each)
        threads[0] = thread.create(deposit_worker)
        threads[0].data = &account
        threads[0].user_index = 50
        
        threads[1] = thread.create(deposit_worker)
        threads[1].data = &account
        threads[1].user_index = 50
        
        // Withdrawers (try to withdraw 30 each, 100 times)
        // Some withdrawals may fail if balance insufficient
        threads[2] = thread.create(withdrawal_worker)
        threads[2].data = &account
        threads[2].user_index = 30
        
        threads[3] = thread.create(withdrawal_worker)
        threads[3].data = &account
        threads[3].user_index = 30
        
        // Start and wait
        for t in threads do thread.start(t)
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("Initial balance: $%d\n", initial_balance)
        fmt.printf("Final balance:   $%d\n", account.balance)
        
        // With guards, no deadlock should occur
        if account.balance >= 0 {
            fmt.println("✓ Test 1 PASSED - No deadlock, balance is valid")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED - Invalid balance!")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Transfer between accounts (nested guards)
    // ========================================================================
    fmt.println("--- Test 2: Transfer Between Accounts (Nested Guards) ---")
    fmt.println()
    
    {
        checking := Account{balance = 1000, name = "Checking"}
        savings := Account{balance = 500, name = "Savings"}
        
        fmt.printf("Before: Checking=$%d, Savings=$%d\n",
                   checking.balance, savings.balance)
        
        // Transfer $300 from checking to savings
        success := transfer(&checking, &savings, 300)
        
        fmt.printf("After:  Checking=$%d, Savings=$%d\n",
                   checking.balance, savings.balance)
        
        if success && checking.balance == 700 && savings.balance == 800 {
            fmt.println("✓ Test 2 PASSED - Transfer successful")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED - Transfer failed!")
        }
    }
    fmt.println()
    
    // ========================================================================
    // PATTERN SUMMARY
    // ========================================================================
    fmt.println("--- Guard Pattern Summary ---")
    fmt.println()
    fmt.println("// Old way (error-prone):")
    fmt.println("sync.mutex_lock(&m)")
    fmt.println("// ... critical section ...")
    fmt.println("sync.mutex_unlock(&m)  // Easy to forget!")
    fmt.println()
    fmt.println("// New way (safe):")
    fmt.println("if sync.guard(&m) {")
    fmt.println("    // ... critical section ...")
    fmt.println("}  // Automatic unlock!")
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
    fmt.println("Example 10 completed!")
}

/*
    EXPECTED OUTPUT:
    ================
    ============================================================
    Example 10: Mutex Guard - Automatic Unlocking
    ============================================================
    
    --- Test 1: Safe Concurrent Operations with Guards ---
    
    [deposit_safe] Deposited 50, new balance: ...
    ...
    Initial balance: $10000
    Final balance:   $...
    ✓ Test 1 PASSED - No deadlock, balance is valid
    
    --- Test 2: Transfer Between Accounts (Nested Guards) ---
    
    Before: Checking=$1000, Savings=$500
    [transfer] Checking -> Savings: $300
    After:  Checking=$700, Savings=$800
    ✓ Test 2 PASSED - Transfer successful
    
    ============================================================
    TEST RESULTS
    ============================================================
    Tests passed: 2/2
    ✓ All tests PASSED!
    
    KEY TAKEAWAYS:
    ==============
    1. sync.guard() automatically unlocks on scope exit
    2. Works with if statements for clear critical section scope
    3. Prevents deadlock from forgotten unlocks
    4. Handles all exit paths (return, break, early exit)
    5. sync.guard() works with any lockable type (Mutex, RW_Mutex, etc.)
    6. Can nest guards for multiple locks (but beware deadlock order!)
*/
