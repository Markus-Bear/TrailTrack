# API reference

The backend's REST API. The **Login** column says who can call each endpoint:
**No** means anyone, **Yes** needs a login token and **Admin** needs an
administrator's token.

## Login tokens

Register or log in to get a token. Send it in an
`Authorization: Bearer <token>` header. Tokens expire after 7 days.

## Order of conditions

A trail's conditions are listed with closures first (the best confirmed
first), then the highest severity, then the newest. A trail's **worst
condition** is the first in that order. A closure is always `HIGH` and needs
no `severity`. `closed` and `closureReporters` say whether a trail counts as
closed (see [Closures](how-it-works.md#closures)).

Each condition has `reporters` (how many different users have seen it),
`lastConfirmedAt` (when one last said it is still there, or null) and
`saidGone` (1 once a user says a confirmed problem is gone). See
[Confirming reports](how-it-works.md#confirming-reports).

## Auth

| Method | Path | Login | Description |
|---|---|---|---|
| POST | `/api/auth/register` | No | Creates an account and returns a login token |
| POST | `/api/auth/login` | No | Returns a login token for an email and password |
| GET | `/api/auth/me` | Yes | Returns the logged-in user's account |

## Trails

| Method | Path | Login | Description |
|---|---|---|---|
| GET | `/api/trails` | No | Every trail as GeoJSON, simplified for map display. Each has its worst condition, how many more it has, `closed` and `closureReporters` |
| GET | `/api/trails/search?q=&lat=&lon=&radiusKm=&difficulty=` | No | Trails by name, by one or more difficulties (`Easy`, `Moderate`, `Challenging`) and/or within a radius of a position, nearest first. Each has its worst condition, how many more it has, `closed` and `closureReporters` |
| GET | `/api/trails/{id}` | No | One trail's details, current conditions, reports that have not expired, the routes it shares path with, `closed`, `closureReporters` and `openReporters`. Reports include located reports from other routes on the same stretch of path, until the route they were made on ends them (see [Closures](how-it-works.md#closures)) |
| POST | `/api/trails/{id}/reports` | Yes | Reports a trail's condition, optionally with a `location` within 100 m of the trail. The location is stored snapped onto the trail and ignored for `CLEAR`. A report sent later can say when it was made in `reportedAt`, up to 30 days ago. Its lifetime counts from then. Sending the same `clientRef` again returns the stored report |
| PUT | `/api/reports/{id}/vote` | Yes | Says whether a reported problem is still there, with `stillThere` true or false. A new answer replaces the user's old one. The reply's `counted` is false for an account less than a day old. 409 if the report has expired or was ended, 404 if it was taken down |

## Walks

| Method | Path | Login | Description |
|---|---|---|---|
| GET | `/api/walks` | No | Upcoming scheduled walks, soonest first, with the meeting point only when logged in. Optional filters: `thisWeek=true`, `trailId`, or `lat`, `lon` and `radiusKm` (25 by default) for trails starting nearby |
| GET | `/api/walks/mine` | Yes | Walks the user is going to, interested in or organising. Includes cancelled or removed walks and those from the last 30 days |
| POST | `/api/walks` | Yes | Organises a walk on a trail, at most a year ahead. The organiser is going. Sending the same `clientRef` again returns the stored walk |
| GET | `/api/walks/{id}` | No | A walk with how many are going and interested. The meeting point and the caller's own RSVP are included only when logged in. Never the attendee list, which has its own endpoint |
| PUT | `/api/walks/{id}/rsvp` | Yes | Says the user is `GOING` or `INTERESTED`. 409 if the walk is full, cancelled or has started |
| DELETE | `/api/walks/{id}/rsvp` | Yes | Cancels the user's answer. Organisers cannot leave their own walk |
| GET | `/api/walks/{id}/attendees` | Yes | The names of everyone going or interested. Only for the organiser and people who are going: someone who is only interested gets 403. 409 if the walk was removed |
| POST | `/api/walks/{id}/cancel` | Yes | Cancels the walk. Only for its organiser |

## Admin

| Method | Path | Login | Description |
|---|---|---|---|
| POST | `/api/admin/trails/import` | Admin | Imports County Laois trails from the Sport Ireland register and rebuilds the shared path network |
| POST | `/api/admin/trails/network` | Admin | Rebuilds the shared path network on its own |
| DELETE | `/api/admin/walks/{id}` | Admin | Takes down a walk. Nobody can join it. Its title, description, meeting point, organiser and attendees are hidden |
| DELETE | `/api/admin/reports/{id}` | Admin | Takes down a condition report, so it no longer counts towards any trail's conditions |

## Rate limits

Some requests are limited. Over the limit the answer is 429, with a message
and a `Retry-After` header in seconds.

| Action | Limit | Counted by |
|---|---|---|
| Registering | 20 an hour | Network address |
| Logging in | 30 in 15 minutes | Network address |
| Reporting a condition | 15 an hour | User |
| Saying whether a problem is still there | 30 an hour | User |
| Organising a walk | 10 an hour | User |
| Answering or leaving walks | 30 an hour | User |

The limits are the `trailtrack.rate-limit` settings in
`application.properties`. The counts are kept in memory. They start again
when the backend restarts and each server has its own.
