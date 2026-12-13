// SPDX-License-Identifier: Apache-2.0
// Legacy MediaTek C linkage for BoringSSL's pthread-based CRYPTO_MUTEX API.
// This is lock compatibility only; all cryptography remains platform BoringSSL.
#include <pthread.h>
#include <stdlib.h>

extern "C" {
__attribute__((visibility("default"))) void CRYPTO_MUTEX_init(pthread_rwlock_t* lock) {
    if (pthread_rwlock_init(lock, nullptr) != 0) abort();
}
__attribute__((visibility("default"))) void CRYPTO_MUTEX_cleanup(pthread_rwlock_t* lock) {
    pthread_rwlock_destroy(lock);
}
__attribute__((visibility("default"))) void CRYPTO_MUTEX_lock_read(pthread_rwlock_t* lock) {
    if (pthread_rwlock_rdlock(lock) != 0) abort();
}
__attribute__((visibility("default"))) void CRYPTO_MUTEX_lock_write(pthread_rwlock_t* lock) {
    if (pthread_rwlock_wrlock(lock) != 0) abort();
}
__attribute__((visibility("default"))) void CRYPTO_MUTEX_unlock_read(pthread_rwlock_t* lock) {
    if (pthread_rwlock_unlock(lock) != 0) abort();
}
__attribute__((visibility("default"))) void CRYPTO_MUTEX_unlock_write(pthread_rwlock_t* lock) {
    if (pthread_rwlock_unlock(lock) != 0) abort();
}
}
