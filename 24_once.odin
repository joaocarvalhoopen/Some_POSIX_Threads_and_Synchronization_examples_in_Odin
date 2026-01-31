/*
    Example 24: Once - One-Time Initialization
    ===========================================
    
    This example demonstrates the Once primitive, which ensures
    initialization code runs exactly once, even with multiple threads.
    
    KEY CONCEPTS:
    -------------
    1. sync.Once - Once primitive type
    2. sync.once_do() - Execute function exactly once
    3. Thread-safe initialization
    4. Singleton pattern
    
    WHY USE ONCE?
    -------------
    When multiple threads might try to initialize a shared resource,
    Once ensures:
    - Initialization happens exactly once
    - All threads wait until initialization completes
    - Thread-safe without explicit locking
    
    USE CASES:
    ----------
    - Lazy initialization of singletons
    - One-time configuration loading
    - Resource initialization on first use
*/

package main

import "core:fmt"
import "core:thread"
import "core:sync"
import "core:time"

// ============================================================================
// EXAMPLE 1: Simple initialization
// ============================================================================
Simple_Data :: struct {
    once:        sync.Once,
    initialized: bool,
    init_count:  int,  // Should always be 1
}

simple_init :: proc(data: rawptr) {
    d := cast(^Simple_Data)data
    fmt.println(">>> Initializing (this should print ONCE) <<<")
    time.sleep(50 * time.Millisecond)  // Slow init
    d.initialized = true
    d.init_count += 1
}

simple_worker :: proc(t: ^thread.Thread) {
    data := cast(^Simple_Data)t.data
    id := t.user_index
    
    fmt.printf("[Thread %d] Requesting initialization...\n", id)
    sync.once_do(&data.once, simple_init, data)
    fmt.printf("[Thread %d] Initialization complete, using resource\n", id)
}

// ============================================================================
// EXAMPLE 2: Singleton pattern
// ============================================================================
Config :: struct {
    database_url: string,
    port:         int,
    debug:        bool,
    loaded:       bool,
}

// Global singleton (in real code, might be file-scoped)
global_config: Config
config_once: sync.Once

load_config :: proc(_: rawptr) {
    fmt.println(">>> Loading configuration... <<<")
    time.sleep(30 * time.Millisecond)
    
    global_config = Config{
        database_url = "postgres://localhost:5432/db",
        port         = 8080,
        debug        = true,
        loaded       = true,
    }
    fmt.println(">>> Configuration loaded! <<<")
}

get_config :: proc() -> ^Config {
    sync.once_do(&config_once, load_config, nil)
    return &global_config
}

Config_Worker_Data :: struct {
    id:     int,
    config: ^Config,
}

config_worker :: proc(t: ^thread.Thread) {
    id := t.user_index
    
    fmt.printf("[Worker %d] Getting config...\n", id)
    config := get_config()
    fmt.printf("[Worker %d] Got config: port=%d, debug=%v\n",
               id, config.port, config.debug)
}

// ============================================================================
// EXAMPLE 3: Resource initialization with value
// ============================================================================
Database_Connection :: struct {
    connection_string: string,
    connected:         bool,
    query_count:       int,
}

DB_State :: struct {
    once: sync.Once,
    conn: Database_Connection,
}

db_connect :: proc(data: rawptr) {
    state := cast(^DB_State)data
    fmt.println(">>> Establishing database connection... <<<")
    time.sleep(40 * time.Millisecond)
    
    state.conn = Database_Connection{
        connection_string = "Connected to MyDB",
        connected         = true,
        query_count       = 0,
    }
    fmt.println(">>> Database connected! <<<")
}

DB_Worker_Data :: struct {
    state: ^DB_State,
    mutex: ^sync.Mutex,
}

db_worker :: proc(t: ^thread.Thread) {
    data := cast(^DB_Worker_Data)t.data
    id := t.user_index
    
    // This ensures connection is established exactly once
    sync.once_do(&data.state.once, db_connect, data.state)
    
    // Use the connection (thread-safe access to query_count)
    sync.mutex_lock(data.mutex)
    data.state.conn.query_count += 1
    fmt.printf("[Thread %d] Query #%d executed\n", id, data.state.conn.query_count)
    sync.mutex_unlock(data.mutex)
}

// ============================================================================
// MAIN FUNCTION
// ============================================================================
main :: proc() {
    fmt.println("============================================================")
    fmt.println("Example 24: Once - One-Time Initialization")
    fmt.println("============================================================")
    fmt.println()
    
    tests_passed := 0
    total_tests := 3
    
    // ========================================================================
    // TEST 1: Multiple threads try to initialize
    // ========================================================================
    fmt.println("--- Test 1: Simple Once Initialization ---")
    fmt.println()
    
    {
        data: Simple_Data
        threads: [5]^thread.Thread
        
        // Start 5 threads, all trying to initialize
        for i in 0..<5 {
            threads[i] = thread.create(simple_worker)
            threads[i].data = &data
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("\nInit count: %d (should be 1)\n", data.init_count)
        fmt.printf("Initialized: %v\n", data.initialized)
        
        if data.init_count == 1 && data.initialized {
            fmt.println("✓ Test 1 PASSED - Init ran exactly once!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 1 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 2: Singleton pattern
    // ========================================================================
    fmt.println("--- Test 2: Singleton Config ---")
    fmt.println()
    
    {
        threads: [4]^thread.Thread
        
        for i in 0..<4 {
            threads[i] = thread.create(config_worker)
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        if global_config.loaded && global_config.port == 8080 {
            fmt.println("✓ Test 2 PASSED - Singleton works!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 2 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // TEST 3: Database connection initialization
    // ========================================================================
    fmt.println("--- Test 3: Database Connection ---")
    fmt.println()
    
    {
        state: DB_State
        mutex: sync.Mutex
        
        worker_data := DB_Worker_Data{
            state = &state,
            mutex = &mutex,
        }
        
        threads: [4]^thread.Thread
        
        for i in 0..<4 {
            threads[i] = thread.create(db_worker)
            threads[i].data = &worker_data
            threads[i].user_index = i + 1
            thread.start(threads[i])
        }
        
        for t in threads {
            thread.join(t)
            thread.destroy(t)
        }
        
        fmt.printf("\nConnection: %s\n", state.conn.connection_string)
        fmt.printf("Total queries: %d\n", state.conn.query_count)
        
        if state.conn.connected && state.conn.query_count == 4 {
            fmt.println("✓ Test 3 PASSED - DB initialized once, used 4 times!")
            tests_passed += 1
        } else {
            fmt.println("✗ Test 3 FAILED")
        }
    }
    fmt.println()
    
    // ========================================================================
    // ONCE EXPLANATION
    // ========================================================================
    fmt.println("--- How Once Works ---")
    fmt.println()
    fmt.println("Problem:")
    fmt.println("  if !initialized {")
    fmt.println("      initialize()  // Race condition!")
    fmt.println("      initialized = true")
    fmt.println("  }")
    fmt.println()
    fmt.println("Solution with Once:")
    fmt.println("  once: sync.Once")
    fmt.println("  sync.once_do(&once, init_fn, data)")
    fmt.println()
    fmt.println("Guarantees:")
    fmt.println("  - init_fn called exactly once")
    fmt.println("  - All callers wait until init completes")
    fmt.println("  - Thread-safe without explicit mutex")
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
    fmt.println("Example 24 completed!")
}

/*
    KEY TAKEAWAYS:
    ==============
    1. Once ensures initialization runs exactly once
    2. All threads wait until initialization completes
    3. Perfect for singleton and lazy initialization patterns
    4. More efficient than manual flag + mutex approach
    5. once_do takes: once pointer, function, optional data
    6. Once cannot be reset - it's one-time only
*/
