# Forms and uploads

HTML forms send their fields in the request body, encoded one of two ways.
mongoose parses both.

## Plain forms

A form without `enctype` sends `application/x-www-form-urlencoded`. Read it
with `parse_urlencoded()`:

```r
html <- c("Content-Type" = "text/html; charset=utf-8")

form <- '<form action="/hello" method="post">
  <input name="name"><button type="submit">Send</button>
</form>'

routes <- Routes() |>
  GET("/", \(req) Response(form, headers = html)) |>
  POST("/hello", \(req) {
    fields <- parse_urlencoded(req)
    Response(paste("Hello,", fields$name))
  })
```

## File uploads

A form with `enctype="multipart/form-data"` can send files. Read it with
`parse_multipart()`:

```r
form <- '<form action="/upload" method="post" enctype="multipart/form-data">
  <input name="name"><input type="file" name="file">
  <button type="submit">Send</button>
</form>'

routes <- Routes() |>
  GET("/", \(req) Response(form, headers = html)) |>
  POST("/upload", \(req) {
    fields <- parse_multipart(req)
    Response(paste("Got", fields$file$filename, "from", fields$name))
  })
```

## What you get back

Both return a named `list` with one entry per field, in the order sent:

- a plain field is a `character` string;
- an uploaded file is a `list` with `filename` and `data`, a `raw` vector;
- a name sent more than once appears more than once, and `$` gives the first.

Save an upload with `writeBin(fields$file$data, path)`.

## Body size limit

Request bodies are limited to 3 MB by default. A larger request gets a
`413 Content Too Large` reply before its body is read. Raise the limit
with `max_body()`:

```r
app <- App(routes = routes) |>
  max_body(50 * 1024^2) # 50 MB
```

Bodies are held in memory while they arrive, so a large limit lets each
client use that much memory.

See also: [parse_form](../reference/parse_form.html),
[max_body](../reference/max_body.html), and the
[file upload example](../2-examples/1-file-upload.md).
