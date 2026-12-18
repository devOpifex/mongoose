# Requests

Every handler gets the request as a `Request`. You read its properties
with `@`:

- `method`: the HTTP method, e.g. `"GET"`.
- `path`: the path, without the query string.
- `query`: the raw query string, without the `?`, e.g. `"page=2&sort=name"`.
- `headers`: a named `character` vector, with names in lowercase.
- `body`: a `raw` vector, as sent. It may be binary.
- `params`: a `list` of the path's `:param` values, e.g. `req@params$id`.
- `cookies`: a named `list` of the cookies sent, see [Cookies](4-cookies.md).
- `locals`: a `list` of values that middleware stored with `set_local()`, see [Middleware](5-middleware.md).
- `server`: the running `Server`, to `publish()` to websocket topics, see [Websockets](7-websockets.md).

The server builds the request: you never create one yourself.

## Headers

Header names are lowercase. A header that was not sent is `NA`:

```r
routes <- Routes() |>
  GET("/agent", \(req) {
    agent <- req@headers["user-agent"]
    if (is.na(agent)) agent <- "unknown"
    Response(paste("You are", agent))
  })
```

## Body

The body is `raw` so binary uploads survive intact. Turn text into a string
with `rawToChar()`, and parse JSON from there:

```r
routes <- Routes() |>
  POST("/sum", \(req) {
    numbers <- jsonlite::fromJSON(rawToChar(req@body))
    Response(as.character(sum(numbers)))
  })
```

```sh
curl -d '[1, 2, 3]' http://127.0.0.1:3000/sum
# 6
```

For forms, use `parse_urlencoded()` or `parse_multipart()`, see
[Forms and uploads](3-forms-and-uploads.md).

## Printing

Printing a request shows its method and path, handy while debugging:

```r
GET(routes, "/debug", \(req) {
  print(req)
  # <mongoose::Request> GET /debug
  Response("ok")
})
```

See also: [Request](../reference/Request.html).
