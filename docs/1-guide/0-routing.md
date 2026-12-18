# Routing

## Methods

Add a route with the function named after its HTTP method:
`GET()`, `POST()`, `PUT()`, `DELETE()`, `PATCH()`, `HEAD()` and `OPTIONS()`.
`ALL()` matches any method. They are in capitals so they do not mask base
R's `get()`, `head()`, `options()` or `all()`. Each takes the `App` first,
so routes pipe straight onto it.

```r
app <- App() |>
  GET("/users", \(req) Response("list users")) |>
  POST("/users", \(req) Response("create a user", 201L)) |>
  DELETE("/users/:id", \(req) Response(status = 204L)) |>
  ALL("/ping", \(req) Response(paste("pong to a", req@method)))
```

## Path parameters

A path segment that starts with `:` matches any single segment. Its value
is in `req@params`, by name:

```r
app <- App() |>
  GET("/users/:id/posts/:post", \(req) {
    Response(paste("Post", req@params$post, "by user", req@params$id))
  })
```

`/users/7/posts/12` answers `Post 12 by user 7`. A parameter is always a
string: convert it with `as.integer()` and the like.

## Path rules

A path must:

- start with `/`;
- not contain `*`, `#` or `?`;
- have at most 15 `:params`, with unique names.

Anything else is an error when the route is added, not when it is requested.

## No match

A request that matches no route, and no [static directory](6-static-files.md),
gets a `404 Not Found`.

Set your own reply with `not_found()`. It takes a handler, like a route's,
and you choose the status:

```r
app <- App() |>
  GET("/users", \(req) Response("list users")) |>
  not_found(\(req) Response(paste("Nothing at", req@path), 404L))
```

Middleware do not run for it.

See also: [handlers](../reference/handlers.html),
[not_found](../reference/not_found.html).
