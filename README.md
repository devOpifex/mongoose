
# mongoose

<!-- badges: start -->
<!-- badges: end -->

The goal of mongoose is to ...

## Installation

You can install the development version of mongoose from [GitHub](https://github.com/) with:

``` r
# install.packages("pak")
pak::pak("devOpifex/mongoose")
```

## Example

A small web server with a few routes, all served under `/api`:

```r
library(mongoose)

routes <- Routes() |>
  get("/hello", \(req) "Hello from R!") |>
  post("/echo", \(req) req$body) |>
  get("/whoami", \(req) {
    paste("You sent", req$method, req$path, "with query", req$query)
  }) |>
  get("/json", \(req) {
    list(
      status = 201L,
      headers = c("Content-Type" = "application/json"),
      body = '{"ok":true}'
    )
  }) |>
  get("/bytes", \(req) as.raw(c(0x48, 0x69, 0x0a))) |>
  get("/users/:id", \(req) paste("User", req$params$id)) |>
  get("/error", \(req) stop("boom"))

app <- App(routes = Router(base_path = "/api", routes = routes))

run(app, port = 3000L)
```

`run()` blocks until you press Ctrl+C.

## Static files

`static()` serves files for requests under `/<target>/` that no route matched.
The full request path is looked up under the directory, so
`/static/app.css` is read from `www/static/app.css`:

```r
app <- App(routes = Router(base_path = "/api", routes = routes)) |>
  static("www", target = "static")
```

A request for a directory serves its `index.html`. Directories are never listed.


## Websocket

`websocket()` upgrades requests to `path` (default `/ws`, not under the
router's base path) and runs R callbacks: `on_open` with the upgrade request,
`on_message` with each message, a `character` string for text frames and a
`raw` vector for binary ones. Nothing is sent back to the client.

```r
app <- App(routes = Router(base_path = "/api", routes = routes)) |>
  websocket(
    on_open = \(req) message("websocket open on ", req$path),
    on_message = \(msg) print(msg)
  )
```
