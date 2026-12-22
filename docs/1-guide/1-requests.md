# Requests

Every handler gets the request as a `Request`. You read its properties
with `@`:

- `method`: the HTTP method, e.g. `"GET"`.
- `path`: the path, without the query string.
- `query`: the raw query string, without the `?`, e.g. `"page=2&sort=name"`, see [Query string](#query-string).
- `headers`: a named `character` vector, with names in lowercase.
- `body`: a `raw` vector, as sent. It may be binary.
- `params`: a `list` of the path's `:param` values, e.g. `req@params$id`.
- `remote_addr`: the client's IP address, e.g. `"127.0.0.1"`, see [Client address](#client-address).
- `remote_port`: the client's port, an `integer`.
- `cookies`: a named `list` of the cookies sent, see [Cookies](4-cookies.md).
- `locals`: a `list` of values that middleware stored with `set_local()`, see [Middleware](5-middleware.md).
- `server`: the running `Server`, to `publish()` to websocket topics, see [Websockets](7-websockets.md).

The server builds the request: you never create one yourself.

## Query string

`parse_query()` turns the query string into a named `list`, decoding `%XX`
escapes and `+` as a space. A field that was not sent is `NULL`:

```r
app <- App() |>
  GET("/search", \(req) {
    q <- parse_query(req)
    page <- if (is.null(q$page)) 1L else as.integer(q$page)
    Response(paste("Page", page))
  })
```

A repeated name, as in `?tag=a&tag=b`, appears once per value; `$` gives the
first, `q[names(q) == "tag"]` gives all of them.

## Headers

Header names are lowercase. A header that was not sent is `NA`:

```r
app <- App() |>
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
app <- App() |>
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

## Client address

`remote_addr` and `remote_port` identify the other end of the connection.
Behind a reverse proxy that is the proxy, not the visitor: read the header
your proxy sets, e.g. `req@headers["x-forwarded-for"]`. Only trust it if every
request goes through the proxy, as clients can send that header themselves.

See [Rate limiting](5-middleware.md#rate-limiting) for an example.

## Printing

Printing a request shows its method and path, handy while debugging:

```r
app <- App() |>
  GET("/debug", \(req) {
    print(req)
    # <mongoose::Request> GET /debug
    Response("ok")
  })
```

See also: [Request](../reference/Request.html).
