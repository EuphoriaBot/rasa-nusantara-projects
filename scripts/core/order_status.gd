extends RefCounted

## Canonical lifecycle states for product orders.
const WAITING: String = "waiting"
const QUEUED: String = "queued"
const PREPARING: String = "preparing"
const COMPLETED: String = "completed"
