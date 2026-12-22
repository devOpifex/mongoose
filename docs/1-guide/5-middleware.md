# Middleware

`middleware()` adds a function that runs before the route's handler.
Middleware are plain handlers: they take the request, and run in the order
added.

## What a middleware returns

- A `Response`: it is sent at once. The handler and any later middleware do not run.
- `NULL`: go on with the same request.
- The `Request`, changed, e.g. with `set_local()`: go on with that one.
- A promise of any of these, see [Async](8-async.md).

## Limit to a path

`path` limits a middleware to a prefix. `path = "/api"` matches `/api` and
`/api/...`, not `/apix`. Without `path`, it runs for every route.

## Limit to a route

Pass `middleware`, a list of functions, when adding the route. They run after
the app's middleware:

```r
auth <- \(req) {
  if (is.na(req@headers["x-token"])) Response("Unauthorized", 401L)
}

app <- App() |>
  GET("/admin", \(req) Response("Admin"), middleware = list(auth))
```

## Pass values on

`set_local(req, name, value)` stores a value for later middleware and the
handler, which read it from `req@locals`. Return the request it gives back.

## Example

```r
app <- App() |>
  GET("/users/me", \(req) Response(req@locals$user)) |>
  # log every request
  middleware(\(req) {
    cat(req@method, req@path, "\n")
    NULL
  }) |>
  # require a token under /users
  middleware(\(req) {
    if (is.na(req@headers["x-token"])) Response("Unauthorized", 401L)
  }, path = "/users") |>
  # look up the user
  middleware(\(req) set_local(req, "user", "alice"))
```

```sh
curl http://127.0.0.1:3000/users/me
# Unauthorized

curl -H 'x-token: 1' http://127.0.0.1:3000/users/me
# alice
```

## Rate limiting

Count requests per client address, and refuse those over the limit. This one
allows `max` requests per window of `seconds`:

```r
rate_limit <- function(max, seconds) {
  window <- 0
  counts <- list()
  function(req) {
    now <- as.numeric(Sys.time()) %/% seconds
    if (now != window) {
      window <<- now
      counts <<- list()
    }
    n <- sum(counts[[req@remote_addr]], 1)
    counts[[req@remote_addr]] <<- n
    if (n > max) Response("Too many requests", 429L)
  }
}

app <- App() |>
  GET("/", \(req) Response("Hello")) |>
  middleware(rate_limit(max = 100, seconds = 60))
```

## When middleware runs

Middleware only run for requests that match a route. Static files and 404s,
including a [`not_found()`](0-routing.md#no-match) handler, skip them.

See also: [middleware](../reference/middleware.html),
[set_local](../reference/set_local.html).
