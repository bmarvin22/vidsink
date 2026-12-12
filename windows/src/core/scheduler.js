// Runs a limited number of downloads at once. Higher priority goes first.

export class Scheduler {
  constructor({ limit = 2, delaySeconds = 0, execute } = {}) {
    this.limit = Math.max(1, Number(limit) || 1)
    this.delaySeconds = Math.max(0, Math.min(60, Number(delaySeconds) || 0))
    this.execute = execute
    this.waiting = []
    this.active = new Map()
    this.stopped = false
  }

  /** A pause before the next download keeps a long queue from being stopped by the site. */
  setDelay(seconds) {
    this.delaySeconds = Math.max(0, Math.min(60, Number(seconds) || 0))
  }

  setLimit(limit) {
    this.limit = Math.max(1, Number(limit) || 1)
    this.pump()
  }

  enqueue(task) {
    if (!task?.id) return
    if (this.active.has(task.id) || this.waiting.some((t) => t.id === task.id)) return
    this.waiting.push(task)
    this.pump()
  }

  /** Drop a task that has not started. Returns true when it was still waiting. */
  dequeue(id) {
    const before = this.waiting.length
    this.waiting = this.waiting.filter((task) => task.id !== id)
    return this.waiting.length !== before
  }

  isActive(id) {
    return this.active.has(id)
  }

  get activeCount() {
    return this.active.size
  }

  pump() {
    if (this.stopped) return
    this.waiting.sort((a, b) => (b.priority || 0) - (a.priority || 0) || (a.addedAt || 0) - (b.addedAt || 0))
    while (this.active.size < this.limit && this.waiting.length) {
      const task = this.waiting.shift()
      this.start(task)
    }
  }

  start(task) {
    const done = (result) => {
      this.active.delete(task.id)
      this.onDone?.(task, result)
      if (this.delaySeconds > 0 && this.waiting.length && !this.stopped) {
        setTimeout(() => this.pump(), this.delaySeconds * 1000)
        return
      }
      this.pump()
    }
    this.active.set(task.id, task)
    this.onStart?.(task)
    Promise.resolve()
      .then(() => this.execute(task))
      .then((result) => done({ ok: true, result }))
      .catch((error) => done({ ok: false, error }))
  }

  stop() {
    this.stopped = true
    this.waiting = []
  }
}
