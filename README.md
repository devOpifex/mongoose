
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
  # a string is sent as text/plain
  get("/hello", \(req) "Hello from R!") |>
  # req holds method, path, query, headers and body
  post("/echo", \(req) req$body) |>
  get("/whoami", \(req) {
    paste("You sent", req$method, req$path, "with query", req$query)
  }) |>
  # return a list to set the status and headers
  get("/json", \(req) {
    list(
      status = 201L,
      headers = c("Content-Type" = "application/json"),
      body = '{"ok":true}'
    )
  }) |>
  # a raw vector is sent as-is (application/octet-stream)
  get("/bytes", \(req) as.raw(c(0x48, 0x69, 0x0a))) |>
  # path parameters are in req$params
  get("/users/:id", \(req) paste("User", req$params$id)) |>
  # an R error becomes a 500, and the server keeps running
  get("/error", \(req) stop("boom"))

app <- App(routes = Router(base_path = "/api", routes = routes))

run(app, port = 3000L)
```

`run()` blocks until you press Ctrl+C.

