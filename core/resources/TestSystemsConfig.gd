extends Resource
class_name TestSystemsConfig

## Coverage exceptions of test/TestSystemCoverageCheck (system-start_systems.md, 9b): a location kind,
## site or flotsam id that needs no test location. Each entry: { "id": String, "reason": String }.
@export var exceptions: Array[Dictionary] = []
