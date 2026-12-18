# File upload

An HTML form that uploads a file, saved to `uploads/`. It shows
`parse_multipart()` and a larger body limit with `max_body()`.

```r
library(mongoose)

dir.create("uploads", showWarnings = FALSE)

html <- c("Content-Type" = "text/html; charset=utf-8")

form <- '<!DOCTYPE html>
<html><body>
  <form action="/upload" method="post" enctype="multipart/form-data">
    <input type="text" name="name" placeholder="Your name">
    <input type="file" name="file">
    <button type="submit">Upload</button>
  </form>
</body></html>'

routes <- Routes() |>
  GET("/", \(req) Response(form, headers = html)) |>
  POST("/upload", \(req) {
    fields <- parse_multipart(req)
    file <- fields$file
    if (is.null(file) || !nzchar(file$filename)) {
      return(Response("No file sent", 400L))
    }
    path <- file.path("uploads", basename(file$filename))
    writeBin(file$data, path)
    Response(sprintf(
      "Thanks %s, saved %s (%d bytes)",
      fields$name, path, length(file$data)
    ))
  })

app <- App(routes = routes) |>
  max_body(20 * 1024^2) # 20 MB

run(app, port = 3000L)
```

## Try it

Open http://127.0.0.1:3000, pick a file and upload it. Or with curl:

```sh
curl -F name=Ada -F file=@DESCRIPTION http://127.0.0.1:3000/upload
# Thanks Ada, saved uploads/DESCRIPTION (755 bytes)
```

`basename()` drops any directory from the file name the client sent, so an
upload cannot be written outside `uploads/`. A file larger than 20 MB gets
a `413 Content Too Large` reply.

See also: [Forms and uploads](../1-guide/3-forms-and-uploads.md).
