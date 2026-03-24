# Firestore Trip Logs

- Collection path: `Users/{userId}/Trips/{tripId}`
- Document fields (flattened for querying):
  - `tripId` (string)
  - `userId` (string)
  - `trip` (object; full Trip payload)
  - `uploadedAt` (timestamp)
  - `startTime` (timestamp)
  - `endTime` (timestamp)
  - `distanceMeters` (number)
  - `durationSeconds` (number)
  - `transportationMode` (string; e.g., \"car\", \"bus\", \"train\")
  - `transportationModeLowercase` (string; normalized, used for filters)
  - `callMade` (bool)
  - `alarmRadiusMeters` (number)
  - `deviceInfo` (object; model/system/appVersion/identifier)

## Required Indexes

Create these composite indexes in Firebase console:

1) Filter by transportation mode and sort by most recent
- Collection: `Users/{userId}/Trips`
- Fields:
  - `transportationModeLowercase` Ascending
  - `startTime` Descending

2) Filter by transportation mode and sort by oldest
- Collection: `Users/{userId}/Trips`
- Fields:
  - `transportationModeLowercase` Ascending
  - `startTime` Ascending

Notes:
- Distance range is applied client-side to keep one inequality (`startTime`) in the query.
- Pagination uses `startAfter` with the last `DocumentSnapshot`.


