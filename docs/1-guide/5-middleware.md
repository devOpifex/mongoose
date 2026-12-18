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

## Pass values on

`set_local(req, name, value)` stores a value for later middleware and the
handler, which read it from `req@locals`. Return the request it gives back.

## Example

```r
routes <- Routes() |>
  GET("/users/me", \(req) Response(req@locals$user))

app <- App(routes = routes) |>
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

## When middleware runs

Middleware only run for requests that match a route. Static files and 404s,
including a [`not_found()`](0-routing.md#no-match) handler, skip them.

See also: [middleware](../reference/middleware.html),
[set_local](../reference/set_local.html).
