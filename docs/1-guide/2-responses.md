# Responses

Every handler returns a `Response`:

```r
Response(body = raw(), status = 200L, headers = character())
```

- `body` is a single string, sent as UTF-8, or a `raw` vector.
- `status` is an HTTP status code between 100 and 599.
- `headers` is a named `character` vector. Repeat a name to send a header
  more than once.

## Content type

When `headers` has no `Content-Type` and the body is not empty, it defaults
to `text/plain; charset=utf-8` for a string and `application/octet-stream`
for a `raw` vector. Set it yourself for anything else.

## JSON

```r
json <- c("Content-Type" = "application/json")

routes <- Routes() |>
  GET("/status", \(req) {
    Response(jsonlite::toJSON(list(ok = TRUE), auto_unbox = TRUE), headers = json)
  })
```

## HTML

Send HTML as a string with an HTML content type:

```r
html <- c("Content-Type" = "text/html; charset=utf-8")

routes <- Routes() |>
  GET("/", \(req) Response("<h1>Hello</h1><p>From R.</p>", headers = html))
```

## Redirects and empty replies

```r
routes <- Routes() |>
  GET("/old", \(req) Response(status = 301L, headers = c(Location = "/new"))) |>
  DELETE("/users/:id", \(req) Response(status = 204L))
```

## Binary data

```r
routes <- Routes() |>
  GET("/plot.png", \(req) {
    path <- tempfile(fileext = ".png")
    png(path)
    plot(cars)
    dev.off()
    Response(
      readBin(path, "raw", file.size(path)),
      headers = c("Content-Type" = "image/png")
    )
  })
```

## Errors

A handler that errors, or returns anything other than a `Response`, gets a
`500 Internal Server Error`. The server keeps running.

Set your own reply with `on_error()`. It gets the request and the error and
returns a `Response`; the default logs the error to stderr and sends a plain
500:

```r
app <- App(routes = routes) |>
  on_error(\(req, error) {
    message(conditionMessage(error))
    Response('{"error":"internal"}', 500L, c("Content-Type" = "application/json"))
  })
```

It covers middleware and the `not_found()` handler too.

## Rules

- The server always sets `Content-Length`, so `headers` may not.
- Header names and values may not contain a carriage return or a line feed.
- Use `set_cookie()` to add cookies, see [Cookies](4-cookies.md).

See also: [Response](../reference/Response.html),
[on_error](../reference/on_error.html).
