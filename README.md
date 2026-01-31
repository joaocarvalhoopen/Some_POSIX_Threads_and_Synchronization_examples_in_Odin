# Some POSIX Threads and Synchronization examples in Odin

A comprehensive collection of **50 examples** teaching multithreaded programming in the [Odin programming language](https://odin-lang.org/) using the POSIX threads library (`core:thread`) and synchronization primitives (`core:sync`) for Linux.

## License

MIT License

## Overview

These examples progress from basic thread creation to advanced synchronization patterns. Each example is self-contained, well-documented, and includes built-in tests to verify correctness.

| Part | Examples | Topics |
|------|----------|--------|
| **1. Thread Basics** | 01-08 | Thread creation, data passing, yield, polymorphic data |
| **2. Basic Synchronization** | 09-16 | Mutex, guard, try_lock, recursive mutex, read-write mutex |
| **3. Advanced Synchronization** | 17-24 | Condition variables, semaphores, barriers, wait groups |
| **4. Classic Problems** | 25-30 | Dining philosophers, readers-writers, bank transfers |
| **5. Thread Pools** | 31-36 | Pool basics, parallel for, map, work stealing |
| **6. Advanced Patterns** | 37-50 | Ticket mutex, atomics, futures, pipelines, TLS |

## Running Examples

Each example can be run independently:

```bash
odin run 01_hello_thread.odin -file
```

To run all tests:

```bash
for f in *.odin; do
    echo "Testing $f..."
    odin run "$f" -file
done
```

---

## Part 1: Thread Basics (Examples 01-08)

### [01_hello_thread.odin](01_hello_thread.odin)
**Basic Thread Creation and Joining**

The simplest possible thread example - create a thread, run it, wait for it.

**API Covered:**
- `thread.create()` - Create a new thread (suspended)
- `thread.start()` - Begin thread execution
- `thread.join()` - Wait for thread completion
- `thread.destroy()` - Free thread resources

---

### [02_thread_with_data.odin](02_thread_with_data.odin)
**Passing Data to Threads**

How to pass data to a thread using the `data` field (rawptr).

**API Covered:**
- `thread.Thread.data` - Raw pointer for passing data
- Type casting with `cast(^T)` for data access

---

### [03_multiple_threads.odin](03_multiple_threads.odin)
**Creating and Managing Multiple Threads**

Managing arrays of threads, coordinating multiple workers.

**API Covered:**
- Array of thread pointers
- Loop-based thread creation
- Joining multiple threads

---

### [04_thread_return_data.odin](04_thread_return_data.odin)
**Returning Data from Threads**

Techniques for returning results from thread execution.

**API Covered:**
- Using shared data structures
- Pointer-based result passing
- `thread.user_index` for thread identification

---

### [05_thread_priority.odin](05_thread_priority.odin)
**Thread Priority and Yielding**

Thread priority levels (requires root on Linux) and manual yielding.

**API Covered:**
- `thread.Thread.Priority` enum (`.Low`, `.Normal`, `.High`, `.Highest`)
- `thread.yield()` - Voluntarily give up CPU time

---

### [06_thread_yield.odin](06_thread_yield.odin)
**Cooperative Multitasking with Yield**

Demonstrating cooperative scheduling between threads.

**API Covered:**
- `thread.yield()` for cooperative scheduling
- Thread interleaving patterns

---

### [07_thread_create_start.odin](07_thread_create_start.odin)
**Convenience Thread Creation**

Using `create_and_start` for simpler thread creation.

**API Covered:**
- `thread.create_and_start()` - Combined create + start
- Immediate vs. deferred thread start

---

### [08_thread_poly_data.odin](08_thread_poly_data.odin)
**Polymorphic Data Passing**

Using `create_and_start_with_poly_data` for type-safe data passing.

**API Covered:**
- `thread.create_and_start_with_poly_data()` - Type-safe data copy
- Automatic data copying (up to 64 bytes on 64-bit systems)

---

## Part 2: Basic Synchronization (Examples 09-16)

### [09_mutex_basic.odin](09_mutex_basic.odin)
**Introduction to Mutexes**

Mutual exclusion for protecting shared data.

**API Covered:**
- `sync.Mutex` - Basic mutex type (zero-initialized)
- `sync.mutex_lock()` - Acquire lock
- `sync.mutex_unlock()` - Release lock

---

### [10_mutex_guard.odin](10_mutex_guard.odin)
**RAII-Style Mutex Guards**

Automatic lock release using scoped guards.

**API Covered:**
- `sync.guard()` - Scoped lock guard
- `sync.Mutex_Guard` - Guard type
- `defer` pattern for cleanup

---

### [11_mutex_try_lock.odin](11_mutex_try_lock.odin)
**Non-Blocking Lock Attempts**

Trying to acquire a lock without blocking.

**API Covered:**
- `sync.mutex_try_lock()` - Non-blocking lock attempt
- Lock acquisition strategies

---

### [12_recursive_mutex.odin](12_recursive_mutex.odin)
**Recursive (Reentrant) Mutexes**

Mutexes that can be locked multiple times by the same thread.

**API Covered:**
- `sync.Recursive_Mutex` - Reentrant mutex type
- Nested locking patterns

---

### [13_rw_mutex.odin](13_rw_mutex.odin)
**Read-Write Mutexes**

Multiple readers OR single writer access pattern.

**API Covered:**
- `sync.RW_Mutex` - Read-write mutex
- `sync.shared_lock()` / `sync.shared_unlock()` - Reader locks
- `sync.mutex_lock()` / `sync.mutex_unlock()` - Writer locks

---

### [14_race_condition_demo.odin](14_race_condition_demo.odin)
**Understanding Race Conditions**

Demonstrating what happens without proper synchronization.

**Concepts:**
- Data races
- Lost updates
- Importance of synchronization

---

### [15_counter_mutex.odin](15_counter_mutex.odin)
**Thread-Safe Counter**

Building a thread-safe counter with mutex protection.

**API Covered:**
- Encapsulating mutex with data
- Safe increment/decrement operations

---

### [16_bank_account.odin](16_bank_account.odin)
**Bank Account Example**

Classic thread-safe bank account with deposits and withdrawals.

**Concepts:**
- Critical sections
- Atomic operations on compound data
- Balance consistency

---

## Part 3: Advanced Synchronization (Examples 17-24)

### [17_condition_variable.odin](17_condition_variable.odin)
**Introduction to Condition Variables**

Signaling between threads for coordination.

**API Covered:**
- `sync.Cond` - Condition variable
- `sync.cond_wait()` - Wait for signal
- `sync.cond_signal()` - Wake one waiter
- `sync.cond_broadcast()` - Wake all waiters

---

### [18_producer_consumer.odin](18_producer_consumer.odin)
**Producer-Consumer Pattern**

Classic pattern for decoupling data production and consumption.

**Concepts:**
- Bounded vs unbounded buffers
- Signaling between producers and consumers
- Proper wait loops

---

### [19_bounded_buffer.odin](19_bounded_buffer.odin)
**Bounded Buffer Implementation**

Fixed-size buffer with blocking on full/empty.

**API Covered:**
- Circular buffer techniques
- Two condition variables (not_full, not_empty)

---

### [20_semaphore_basic.odin](20_semaphore_basic.odin)
**Introduction to Semaphores**

Counting semaphores for resource management.

**API Covered:**
- `sync.Sema` - Semaphore type
- `sync.sema_post()` - Increment (signal)
- `sync.sema_wait()` - Decrement (wait)

---

### [21_semaphore_resource.odin](21_semaphore_resource.odin)
**Resource Pool with Semaphores**

Managing a limited pool of resources.

**Concepts:**
- Connection pooling
- Resource limiting
- Semaphores as counters

---

### [22_barrier.odin](22_barrier.odin)
**Thread Barriers**

Synchronization point where all threads must arrive before any proceed.

**API Covered:**
- `sync.Barrier` - Barrier type
- `sync.barrier_init()` - Initialize with party count
- `sync.barrier_wait()` - Wait at barrier

---

### [23_wait_group.odin](23_wait_group.odin)
**Wait Groups**

Waiting for a collection of tasks to complete.

**API Covered:**
- `sync.Wait_Group` - Wait group type
- `sync.wait_group_add()` - Add tasks to wait for
- `sync.wait_group_done()` - Mark task complete
- `sync.wait_group_wait()` - Wait for all tasks

---

### [24_once.odin](24_once.odin)
**One-Time Initialization**

Ensuring code runs exactly once, regardless of thread count.

**API Covered:**
- `sync.Once` - Once type
- `sync.once_do()` - Execute exactly once

---

## Part 4: Classic Problems (Examples 25-30)

### [25_dining_philosophers.odin](25_dining_philosophers.odin)
**Dining Philosophers Problem**

Classic deadlock-prone problem and its solutions.

**Concepts:**
- Deadlock conditions
- Resource ordering
- Timeout-based solutions

---

### [26_readers_writers.odin](26_readers_writers.odin)
**Readers-Writers Problem**

Multiple readers or single writer access pattern.

**Concepts:**
- Reader preference vs writer preference
- Starvation prevention

---

### [27_sleeping_barber.odin](27_sleeping_barber.odin)
**Sleeping Barber Problem**

Producer-consumer with bounded waiting room.

**Concepts:**
- Bounded waiting
- Customer drop-off when full

---

### [28_assembly_line.odin](28_assembly_line.odin)
**Assembly Line Workers Problem**

Coordinated resource sharing among specialized workers.

**Concepts:**
- Semaphore-based signaling
- Component matching
- Multi-party coordination

---

### [29_bank_transfer.odin](29_bank_transfer.odin)
**Multi-Account Bank Transfers**

Safe transfers between multiple accounts.

**Concepts:**
- Two-phase locking
- Lock ordering to prevent deadlock
- Atomic multi-account operations

---

### [30_parallel_sum.odin](30_parallel_sum.odin)
**Parallel Array Summation**

Dividing work across multiple threads.

**Concepts:**
- Work partitioning
- Result aggregation
- Parallel reduction

---

## Part 5: Thread Pools (Examples 31-36)

### [31_thread_pool_basic.odin](31_thread_pool_basic.odin)
**Introduction to Thread Pools**

Reusing threads for multiple tasks.

**API Covered:**
- `thread.Pool` - Built-in thread pool
- `thread.pool_init()` - Initialize pool
- `thread.pool_start()` - Start worker threads
- `thread.pool_finish()` - Wait for completion
- `thread.pool_destroy()` - Cleanup

---

### [32_thread_pool_tasks.odin](32_thread_pool_tasks.odin)
**Submitting Multiple Tasks**

Adding work to the thread pool.

**API Covered:**
- `thread.pool_add_task()` - Submit work
- `thread.Task` - Task structure
- Task procedures and data

---

### [33_thread_pool_results.odin](33_thread_pool_results.odin)
**Collecting Results from Thread Pool**

Gathering results from parallel tasks.

**Concepts:**
- Result aggregation
- Task completion tracking

---

### [34_parallel_for.odin](34_parallel_for.odin)
**Parallel For-Loop Pattern**

Distributing loop iterations across threads.

**Concepts:**
- Loop parallelization
- Chunk sizing
- Load balancing

---

### [35_parallel_map.odin](35_parallel_map.odin)
**Parallel Map Operation**

Applying a function to all elements in parallel.

**Concepts:**
- Functional parallelism
- Element-wise transformation

---

### [36_work_stealing.odin](36_work_stealing.odin)
**Work Stealing Pattern**

Load balancing through work stealing.

**Concepts:**
- Per-worker queues
- Stealing from busy workers
- Dynamic load balancing

---

## Part 6: Advanced Patterns (Examples 37-50)

### [37_ticket_mutex.odin](37_ticket_mutex.odin)
**Ticket Mutex (Fair Locking)**

FIFO ordering for lock acquisition.

**API Covered:**
- `sync.Ticket_Mutex` - Fair mutex
- Ticket-based ordering

---

### [38_benaphore.odin](38_benaphore.odin)
**Benaphore (Efficient Mutex)**

Atomic + semaphore for efficient locking.

**API Covered:**
- `sync.Benaphore` - Efficient mutex
- Fast-path optimization

---

### [39_monitor.odin](39_monitor.odin)
**Monitor Pattern**

Encapsulating mutex and conditions with data.

**Concepts:**
- Object-oriented synchronization
- Condition predicates
- Monitor invariants

---

### [40_atomic_operations.odin](40_atomic_operations.odin)
**Atomic Operations**

Lock-free programming primitives.

**API Covered:**
- `sync.atomic_load()` - Atomic read
- `sync.atomic_store()` - Atomic write
- `sync.atomic_add()` - Atomic add
- `sync.atomic_exchange()` - Atomic swap
- `sync.atomic_compare_exchange_weak()` - CAS

---

### [41_futures.odin](41_futures.odin)
**Future/Promise Pattern**

Asynchronous computation with deferred results.

**Concepts:**
- Async computation
- Result futures
- Blocking get vs polling

---

### [42_pipeline.odin](42_pipeline.odin)
**Pipeline Pattern**

Multi-stage data processing with bounded channels.

**Concepts:**
- Stage-based processing
- Backpressure
- Graceful shutdown

---

### [43_double_buffer.odin](43_double_buffer.odin)
**Double Buffering**

Overlapping producer and consumer work.

**Concepts:**
- Front/back buffer swapping
- Latency hiding
- Real-time applications

---

### [44_token_bucket.odin](44_token_bucket.odin)
**Token Bucket Rate Limiter**

Controlling operation rates with token bucket.

**Concepts:**
- Rate limiting
- Burst handling
- Time-based refill

---

### [45_countdown_latch.odin](45_countdown_latch.odin)
**Countdown Latch**

One-shot synchronization for multiple completions.

**Concepts:**
- Starting gun pattern
- Waiting for N completions
- vs barriers and wait groups

---

### [46_cyclic_barrier.odin](46_cyclic_barrier.odin)
**Cyclic Barrier**

Reusable barrier with optional action.

**Concepts:**
- Multi-phase algorithms
- Barrier action
- Generation counting

---

### [47_exchanger.odin](47_exchanger.odin)
**Thread Exchanger**

Two-party data exchange.

**Concepts:**
- Paired synchronization
- Data swapping
- Rendezvous pattern

---

### [48_phaser.odin](48_phaser.odin)
**Phaser (Flexible Barrier)**

Dynamic barrier with registration/deregistration.

**Concepts:**
- Dynamic parties
- Tiered synchronization
- Arrive without waiting

---

### [49_fork_join.odin](49_fork_join.odin)
**Fork-Join Pattern**

Divide-and-conquer parallelism.

**Concepts:**
- Recursive parallelism
- Work splitting
- Result combining

---

### [50_thread_local.odin](50_thread_local.odin)
**Thread-Local Storage**

Per-thread data without synchronization.

**API Covered:**
- `@(thread_local)` attribute
- Per-thread variables
- TLS patterns

---

## API Quick Reference

### Thread Management (`core:thread`)

| Function | Description |
|----------|-------------|
| `thread.create(proc)` | Create suspended thread |
| `thread.start(t)` | Begin execution |
| `thread.join(t)` | Wait for completion |
| `thread.destroy(t)` | Free resources |
| `thread.yield()` | Give up CPU time |
| `thread.create_and_start(proc)` | Combined create + start |
| `thread.create_and_start_with_poly_data(data, proc)` | With type-safe data copy |

### Thread Pool (`core:thread`)

| Function | Description |
|----------|-------------|
| `thread.pool_init(&pool, allocator, num_threads)` | Initialize pool |
| `thread.pool_start(&pool)` | Start workers |
| `thread.pool_add_task(&pool, proc, data)` | Submit task |
| `thread.pool_finish(&pool)` | Wait for tasks |
| `thread.pool_destroy(&pool)` | Cleanup |

### Synchronization (`core:sync`)

| Type | Description |
|------|-------------|
| `sync.Mutex` | Basic mutual exclusion |
| `sync.RW_Mutex` | Read-write mutex |
| `sync.Recursive_Mutex` | Reentrant mutex |
| `sync.Ticket_Mutex` | Fair FIFO mutex |
| `sync.Benaphore` | Efficient mutex |
| `sync.Cond` | Condition variable |
| `sync.Sema` | Counting semaphore |
| `sync.Barrier` | Thread barrier |
| `sync.Wait_Group` | Task completion tracker |
| `sync.Once` | One-time initialization |

### Mutex Operations

| Function | Description |
|----------|-------------|
| `sync.mutex_lock(&m)` | Acquire lock |
| `sync.mutex_unlock(&m)` | Release lock |
| `sync.mutex_try_lock(&m)` | Non-blocking attempt |
| `sync.guard(&m)` | RAII-style guard |

### Read-Write Mutex Operations

| Function | Description |
|----------|-------------|
| `sync.shared_lock(&m)` | Acquire read lock |
| `sync.shared_unlock(&m)` | Release read lock |
| `sync.mutex_lock(&m)` | Acquire write lock |
| `sync.mutex_unlock(&m)` | Release write lock |

### Condition Variable Operations

| Function | Description |
|----------|-------------|
| `sync.cond_wait(&c, &m)` | Wait for signal |
| `sync.cond_signal(&c)` | Wake one waiter |
| `sync.cond_broadcast(&c)` | Wake all waiters |

### Semaphore Operations

| Function | Description |
|----------|-------------|
| `sync.sema_post(&s)` | Increment (signal) |
| `sync.sema_wait(&s)` | Decrement (wait) |

### Barrier Operations

| Function | Description |
|----------|-------------|
| `sync.barrier_init(&b, count)` | Initialize with party count |
| `sync.barrier_wait(&b)` | Wait at barrier |

### Wait Group Operations

| Function | Description |
|----------|-------------|
| `sync.wait_group_add(&wg, n)` | Add n tasks |
| `sync.wait_group_done(&wg)` | Mark one complete |
| `sync.wait_group_wait(&wg)` | Wait for all |

### Atomic Operations

| Function | Description |
|----------|-------------|
| `sync.atomic_load(&v)` | Read atomically |
| `sync.atomic_store(&v, val)` | Write atomically |
| `sync.atomic_add(&v, delta)` | Add and return old |
| `sync.atomic_sub(&v, delta)` | Subtract and return old |
| `sync.atomic_exchange(&v, new)` | Swap and return old |
| `sync.atomic_compare_exchange_weak(&v, &expected, new)` | CAS |

---

## Learning Path

**Beginners:** Start with examples 01-08 to understand thread basics.

**Intermediate:** Work through examples 09-24 to master synchronization.

**Advanced:** Study examples 25-36 for classic problems and thread pools.

**Expert:** Explore examples 37-50 for advanced patterns and lock-free programming.

---

## Acknowledgments

- [Odin Programming Language](https://odin-lang.org/)
- POSIX Threads (pthreads) specification
- Classic concurrency literature
