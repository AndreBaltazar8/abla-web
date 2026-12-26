# Abla Web

Abla Web is the application framework above Abla's HTTP, WebSocket, RPC, and
event-driven networking libraries. It complements `abla-mvc`: MVC owns HTML
views and browser actions, while Abla Web owns service composition, API route
groups, middleware, authentication boundaries, and backend integrations.

## Current API

Use `/basic` for routes, middleware, health checks, observability and RPC.
It needs no native grants. Run `ablac package update` after adding the
import. The resolver also follows the package entry, so the lock includes
the three service clients even when your app only compiles the basic modules.

```abla
import github("AndreBaltazar8/abla-web/basic")
import "abla/http"
import "abla/sys/linux/net"
import "abla/http/event"

fun profile(context: WebContext): HttpResponse = webJson(
    "{\"id\":\"${context.parameter("id")}\"}"
)

fun main: int {
    val app = webApp()
    app.use(webSecurityHeaders())
    app.use(webCors(webCorsOptions("https://app.example")))

    val api = app.group("/api/v1")
    api.use(webBodyLimit(32768))
    api.get("/profiles/:id", profile)

    val handleRequest = { request: HttpRequest -> webDispatch(app, request) }
    val server = httpEventServerHandler(handleRequest, ipv4Any(8080))
    server.run()
}
```

Middleware is ordered, composable, and can short-circuit or wrap downstream
handlers. Nested groups inherit middleware and prefixes. The first package
slice includes security headers, CORS/preflight, bearer authentication,
bounded bodies, cookie/session helpers, CSRF protection, callback-backed rate
limiting, request identity, access logs, metrics hooks, liveness/readiness
checks, and compatible `/rpc/:method` routes for existing Abla Mobile clients.

`src/build.ab` can generate a complete event-driven service from imported
`@rpc (string) -> string` actions. This retains the existing typed Abla Mobile
contract while moving routing, middleware, health checks, persistent HTTP, and
backpressure policy into Abla Web.

### Request locals

Middleware can attach request-scoped data for every downstream middleware and
handler. Each `with*Local` call returns an enriched context for `next`; the
caller's context is unchanged and cannot observe locals created downstream.
The no-escape fast router keeps its allocation-free context.

For this handler, import `abla/json` alongside `abla/http` and `abla-web/basic`.

```abla
fun authenticate(token: string): WebAuthResult = WebAuthResult(
    true,
    "user-7",
    "",
    jsonObject(
        ["id", "name"],
        [jsonString("user-7"), jsonString("Andre")]
    )
)

fun profile(context: WebContext): HttpResponse {
    val user = context.jsonLocal("user")
    webJson("{\"name\":\"${user.getString("name")}\"}")
}
```

`withLocal`/`local`, `withIntLocal`/`intLocal`,
`withBoolLocal`/`boolLocal`, and `withJsonLocal`/`jsonLocal` keep retrieval
statically typed. `hasLocal` distinguishes a missing key from a valid empty,
zero, false, or JSON-null value. `state` and `withState` remain compatibility
aliases for string locals. `webBearerAuth` always stores `principal` and, when
provided by `WebAuthResult`, stores the structured JSON `user` as well.

The generated server uses Abla's bounded event runtime, persistent HTTP,
backpressure, idle deadlines, and graceful draining.

## Region-backed hot path

Services whose handlers do not retain request data can opt into a whole-request
allocation region. The compiler infers the callable effect from ordinary Abla
functions and their transitive calls; application code does not need to repeat
an annotation.

```abla
import github("AndreBaltazar8/abla-web/basic")
import "abla/http"
import "abla/sys/linux/net"
import "abla/http/event"

fun plaintext(context: WebContext): HttpResponse =
    httpText("hello, world!\n")

fun handle(request: HttpRequest): HttpResponse =
    webNoEscapeRoute(request, "GET", "/plaintext", plaintext)

fun main: int {
    val server = httpEventServerNoEscapeHandler(
        handle,
        ipv4Any(8080)
    )
    server.run()
}
```

`webNoEscapeRoute` supports exact routes, path parameters, method rejection,
and GET-to-HEAD fallback. `WebScopedApp` adds compiler-checked request-scoped
middleware and downstream typed locals without requiring application-level
`noescape` annotations. Use the unrestricted `WebApp` when middleware must
retain request data beyond the call. Parsing, routing, handler work,
and response framing occur inside one bump region, with only the final encoded
response promoted to the connection output queue.

## Service integrations

The original `import github("AndreBaltazar8/abla-web")` includes the basic
modules and all three adapters. With the current clients, even an app that
only uses routes through that import must approve all three clients. To
use the adapters, review the revisions in your app’s `abla.lock` and add
these lines to the app’s root `abla.toml`:

```toml
[dependencyCompileCapabilities]
abla-postgres = ["trusted.native"]
abla-redis = ["trusted.native"]
abla-nats = ["trusted.native"]
```

These grants allow the clients to define trusted runtime helpers. The app
doesn't need to add `trusted.native` to its own `compileCapabilities`.
The adapters provide the following services:

- `WebPostgresPool` keeps a bounded round-robin set of authenticated wire
  sessions and runs idempotent migration statements;
- `WebRedisStore` supplies a reusable connection, health checks, and atomic
  fixed-window rate-limit decisions; and
- `WebNatsJobs` publishes and requests namespaced Core NATS jobs.

All three expose readiness results that plug into `WebHealthRegistry`. Redis
rate limiting separates the stateful store call from middleware composition,
which lets an application retain its client in an ownership-safe service
boundary and choose fail-open or fail-closed behavior explicitly.

## Development

Build `../ablac`, then run:

```sh
make check
make example
```

The tests and example share the root manifest and lock. To intentionally
update dependencies, run:

```sh
../ablac/build/ablac package update --project .
```

Ordinary builds use the locked revisions and can fetch missing packages.
Applications importing Abla Web pin its transitive clients in their own lock.

Licensed under the Mozilla Public License 2.0.
