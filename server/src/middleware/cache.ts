/**
 * Simple in-memory cache with TTL support for exchange rates and other data.
 * Falls back gracefully when external APIs fail.
 */

interface CacheEntry<T> {
  value: T;
  timestamp: number;
  ttl: number;
}

class Cache {
  private store: Map<string, CacheEntry<any>> = new Map();

  /**
   * Set a value in cache with TTL (in milliseconds)
   */
  set<T>(key: string, value: T, ttlMs: number = 3600000): void {
    this.store.set(key, {
      value,
      timestamp: Date.now(),
      ttl: ttlMs
    });
  }

  /**
   * Get a value from cache if it exists and hasn't expired
   */
  get<T>(key: string): T | null {
    const entry = this.store.get(key);
    if (!entry) return null;

    const age = Date.now() - entry.timestamp;
    if (age > entry.ttl) {
      this.store.delete(key);
      return null;
    }

    return entry.value as T;
  }

  /**
   * Check if a key exists and is valid
   */
  has(key: string): boolean {
    return this.get(key) !== null;
  }

  /**
   * Clear all expired entries
   */
  cleanup(): void {
    const now = Date.now();
    for (const [key, entry] of this.store.entries()) {
      if (now - entry.timestamp > entry.ttl) {
        this.store.delete(key);
      }
    }
  }

  /**
   * Clear all cache
   */
  clear(): void {
    this.store.clear();
  }

  /**
   * Get cache statistics (for debugging)
   */
  stats(): { size: number; entries: string[] } {
    this.cleanup();
    return {
      size: this.store.size,
      entries: Array.from(this.store.keys())
    };
  }
}

// Singleton instance
export const cacheService = new Cache();

// Periodically clean up expired entries (every 5 minutes)
setInterval(() => {
  cacheService.cleanup();
}, 5 * 60 * 1000);
