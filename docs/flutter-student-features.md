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

Validation: both packages pass `flutter analyze`; 50 student tests and 37 host tests pass. The new tests cover exact API paths/methods/payloads/cookie/Origin, real local HTTP response handling, geographic reference resolution and distance, routing cache/credential isolation, server readiness and duplicate checks, closed-window prefill without booking, profile update/retry, route replacement/removal/reopening, complaint submission/details/draft retention, feedback validation/rating, notification read state, narrow-phone map interaction, and safe dashboard polling while a complaint draft is open. Local authenticated GET smoke checks passed for profile, saved route/readiness, complaints, feedback, notifications/count and transport routes without changing student data.

Rebuild from the repository root using `./scripts/build-debug-apk.sh <Mac frontend origin>`. Install `.local/artifacts/bracu-transport-debug.apk` over the earlier preview. Mac backend/frontend/database must stay running; use the current Mac proxy origin for both Server URL and Frontend origin, and keep the phone on the same network. Public map tiles/directions additionally require internet access. No commit, push or merge is part of this work.

## Student visual design

The current design uses shared navy/blue colour tokens, consistent input/button/card shapes, a responsive dashboard shortcut grid, server-data journey counts and upcoming-journey cards. Booking retains the existing route/date/trip/seat/review flow with a visual step indicator. The seat palette distinguishes available, reserved, booked and selected states while retaining the exact server eligibility flags. Student navigation has one brand header with refresh/logout, and shared support screens inherit the same theme. No booking APIs or rules changed.

Responsive regression checks cover 360-pixel phone widths, larger text and seat-label layout. Preview images are rendered from Flutter widgets using explicitly labeled sample data, never injected into production API responses. To regenerate previews with the repository-local Flutter SDK, run student tests with `--dart-define=WRITE_DESIGN_PREVIEWS=true`; images are written to ignored `.local/artifacts/student-dashboard-preview.png` and `student-seats-preview.png`. The preview-only test expects the existing local SDK font cache. UI colours and component layouts can be revised independently later.

The remaining student screens share feature introductions, grouped form cards, readable status pills and illustrated empty states. Profile has an identity/verification card and a separate eligibility form; saved routes separate the current preference from route choices. Complaints distinguish the request from the authority response. Feedback groups rating and references, and notifications distinguish unread/read cards. Route lists and stoppages use route/sequence badges. The campus map appears before its filter controls and retains visible OpenStreetMap attribution inside the map. The two-seat/aisle/two-seat booking layout is retained.

The same optional preview test also writes `student-profile-preview.png`, `student-saved-route-preview.png`, `student-complaints-preview.png`, `student-feedback-preview.png`, `student-notifications-preview.png` and `student-routes-preview.png` into `.local/artifacts/`. All preview account data and messages are test-only samples.

The campus map now includes floating fit-all/campus/zoom controls, distinct campus/stoppage/selection markers, a map legend and mapped-location count. A selected stoppage displays its distance card directly below the map; stoppage search is directly above the map, while route filters follow the distance card. GPS availability remains explicit, and these controls never imply a live bus feed. Camera padding keeps campus labels away from map controls and attribution.

## Full-screen seat selection

Choosing a booking route now opens a dedicated seat-selection page. A single assigned trip is loaded automatically; routes with multiple trips require an explicit departure choice in the seat page. Picking a trip from the booking list also opens this page. Book Bus displays the grouped route list immediately, without a separate Select route button or bus-preview list. Choosing a parent route and its variant opens seats; departure choice stays inside the seat page.

The seat page uses a compact two-seat/aisle/two-seat map with a pinned selection summary and Confirm Booking action. Seat rows adapt to the available height; larger seat counts or larger text can scroll within the seat area without scrolling past route/trip cards. Pickup/drop-off names are always visible on the seat page. Tapping their card opens a dedicated selector and preserves the selected seat. Back returns to trip selection while retaining the current selection until the student changes trip, route or date. Saved-route readiness also opens the seat page for its server-selected trip.

Booking review, server booking-window checks, seat/standing eligibility, double-submit protection, cancellation, ticket rendering and the existing booking API remain unchanged. Additional widget checks cover direct route navigation, explicit multi-trip choice, preserved selection on back, closed-window review, successful submission/details, and pickup/drop-off selection on the dedicated page. The optional design preview test writes `student-seat-screen-preview.png` with test-only sample data.

## Grouped routes and selected journey

The route picker groups the existing route IDs first, then shows each real variant (such as Abdullahpur A/B), followed by its documented travel direction. A saved variant can be tapped to open its matching trips and seats; saving a replacement still uses the existing single-route API.

After a valid documented pickup/drop-off pair is selected, the selector shows a map of that segment. Physical stop IDs join existing pattern coordinates; the bundled location catalog supplies known reference positions. Public OSRM directions pass through the mapped intermediate stops in schedule order. The distance and suggested road line are estimates, not a verified university bus path or live GPS. Missing coordinates prevent a fabricated complete line; routing failures retain known pins. No booking rules or backend endpoints were changed.

After final confirmation succeeds, the review/details flow displays “Booking completed”. A pinned history button returns to Booking History. The actual POST receipt is added to frontend history immediately; availability and history refresh independently, so a refresh failure does not discard the confirmed receipt. Failed or uncertain POSTs never receive a fabricated success entry.
