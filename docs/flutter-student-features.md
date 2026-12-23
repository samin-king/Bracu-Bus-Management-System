# Native student features in the Android debug preview

The student dashboard exposes six additional Flutter screens. The Android host supplies its authenticated `HttpStudentApi` to `StudentFeaturesApi`, so every protected request keeps the existing cookie, Origin, no-store policy and server-side access checks. The backend and database were not modified.

| Screen | Existing endpoints reused |
| --- | --- |
| Student Profile | GET/PATCH `/api/student/profile` |
| Saved Route / One-tap Booking | GET/PUT/DELETE `/api/student/saved-route`, GET `/api/student/saved-route/ready`, existing transport routes and booking trip/seat reads |
| Complaints | GET/POST `/api/student/complaints`, GET `/api/student/complaints/:id`, existing booking history/details |
| Feedback / Rating | GET/POST `/api/feedback?limit=50&offset=…` (pagination applies to GET) |
| Notifications | GET `/api/notifications?limit=50&offset=…`, GET `/api/notifications/unread-count`, PATCH `/api/notifications/:id/read`, PATCH `/api/notifications/read-all` |
| Live Tracking / Campus Map | GET `/api/student/transport/routes`, GET `/api/student/transport/patterns/:id` |

The map asset is copied unchanged from `Client/src/data/transport-locations.json`. Keep the Flutter asset in sync when the reference catalog changes. It supports all inbound route stoppages, route filters, search, selectable markers, campus distance and requested road directions. Inbound patterns match the website's published stoppage-map behavior. Valid administrator coordinates override catalog coordinates. Area references and straight-line estimates remain clearly labeled; unavailable coordinates remain unavailable.

Map tiles use OpenStreetMap with attribution, an identifying package User-Agent, and the map library's normal on-demand caching. Do not bulk-download tiles. Provider settings may be supplied at build time through `MAP_TILE_URL` and `MAP_ROUTER_URL`. The routing client is separate from the authenticated API client: it never receives session cookies. No GPS permissions, device-location collection, simulated buses or ETA claims are added. See [flutter_map documentation](https://docs.fleaflet.dev/) and [OpenStreetMap tile usage policy](https://operations.osmfoundation.org/policies/tiles/).

Only one route can be saved: the existing PUT replaces the server's previous route. Foreground dashboard polling checks server readiness every 30 seconds and on resume. A session-local trip/date guard prevents repeated redirects. Polls do not interrupt seat selections, booking reviews, history, pushed profile/support forms, or an uncertain booking result. The server-selected trip/date is prefilled into the existing booking flow. Students must still select a stop and seat/standing and complete the existing review/confirmation. No booking POST is sent by a saved-route redirect and no local booking-window calculation is added.

Profile editing only PATCHes gender, keeping name/email read-only and refreshing eligibility on return to booking. Complaint categories and body fields match the web implementation, including optional owned-booking references. Complaint details include authority response and related-booking navigation. Feedback supports service/bus/trip/route targets, category comments and 1–5 ratings. Feedback and notifications paginate in server pages of 50. Notifications support unread count, individual/all read actions and links to related complaints/bookings; they are an in-app inbox, not Android push notifications.

Writes have synchronous busy guards and disabled submission controls. Failed writes preserve draft text. An unknown network outcome blocks blind resubmission until the student checks history/saved data and explicitly enables another action. A failed history refresh after a successful write does not turn the successful write into a failed submission. Read failures keep retry/refresh available. Widget lifetime checks ignore results after navigation/disposal.

Validation: both packages pass `flutter analyze`; 42 student tests and 37 host tests pass. The new tests cover exact API paths/methods/payloads/cookie/Origin, real local HTTP response handling, geographic reference resolution and distance, routing cache/credential isolation, server readiness and duplicate checks, closed-window prefill without booking, profile update/retry, route replacement/removal/reopening, complaint submission/details/draft retention, feedback validation/rating, notification read state, narrow-phone map interaction, and safe dashboard polling while a complaint draft is open. Local authenticated GET smoke checks passed for profile, saved route/readiness, complaints, feedback, notifications/count and transport routes without changing student data.

Rebuild from the repository root using `./scripts/build-debug-apk.sh <Mac frontend origin>`. Install `.local/artifacts/bracu-transport-debug.apk` over the earlier preview. Mac backend/frontend/database must stay running; use the current Mac proxy origin for both Server URL and Frontend origin, and keep the phone on the same network. Public map tiles/directions additionally require internet access. No commit, push or merge is part of this work.
