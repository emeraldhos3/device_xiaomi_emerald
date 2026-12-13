// SPDX-License-Identifier: Apache-2.0
#include <assert.h>
#include <pthread.h>
#include <thread>
#include <vector>
extern "C" {
void CRYPTO_MUTEX_init(pthread_rwlock_t*);
void CRYPTO_MUTEX_cleanup(pthread_rwlock_t*);
void CRYPTO_MUTEX_lock_read(pthread_rwlock_t*);
void CRYPTO_MUTEX_lock_write(pthread_rwlock_t*);
void CRYPTO_MUTEX_unlock_read(pthread_rwlock_t*);
void CRYPTO_MUTEX_unlock_write(pthread_rwlock_t*);
}
int main() {
    pthread_rwlock_t lock;
    CRYPTO_MUTEX_init(&lock);
    // Two simultaneous readers must be possible.
    CRYPTO_MUTEX_lock_read(&lock);
    assert(pthread_rwlock_tryrdlock(&lock) == 0);
    pthread_rwlock_unlock(&lock);
    CRYPTO_MUTEX_unlock_read(&lock);
    int counter = 0;
    std::vector<std::thread> writers;
    for (int i = 0; i < 4; ++i) writers.emplace_back([&] {
        for (int j = 0; j < 1000; ++j) {
            CRYPTO_MUTEX_lock_write(&lock);
            ++counter;
            CRYPTO_MUTEX_unlock_write(&lock);
        }
    });
    for (auto& writer : writers) writer.join();
    assert(counter == 4000);
    CRYPTO_MUTEX_cleanup(&lock);
}
