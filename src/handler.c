#include <string.h>
#include "handler.h"

// A :param must capture something: /users/ does not match /users/:id.
// This depends on the request, so it can't be checked in R up front.
static int params_ok(const route_t *r, const struct mg_str *caps) {
  for (int i = 0; i < r->n_params; i++) {
    if (caps[i].len == 0) return 0;
  }
  return 1;
}

// First route whose method and path match wins; NULL if none.
// On a match, caps[0 .. n_params - 1] hold the :param values.
static const route_t *find_route(const app_t *app, struct mg_http_message *hm,
                                 struct mg_str *caps) {
  for (int i = 0; i < app->n_routes; i++) {
    const route_t *r = &app->routes[i];
    int method_ok = strcmp(r->method, "ALL") == 0 ||
                    mg_strcmp(hm->method, mg_str(r->method)) == 0;
    if (!method_ok) continue;
    if (!mg_match(hm->uri, mg_str(r->path), caps)) continue;
    if (!params_ok(r, caps)) continue;
    return r;
  }
  return NULL;
}

// Protect the CHARSXP before ScalarString allocates
static SEXP mkstr(struct mg_str s) {
  SEXP ch = PROTECT(Rf_mkCharLenCE(s.buf, (int) s.len, CE_UTF8));
  SEXP out = Rf_ScalarString(ch);
  UNPROTECT(1);
  return out;
}

// req = list(method, path, query, headers = named chr, body, params = chr);
// params are unnamed here, wrap_handler names them in R
static SEXP build_request(struct mg_http_message *hm, const struct mg_str *caps,
                          int n_params) {
  SEXP params = PROTECT(Rf_allocVector(STRSXP, n_params));
  for (int i = 0; i < n_params; i++) {
    SET_STRING_ELT(params, i, Rf_mkCharLenCE(caps[i].buf, (int) caps[i].len, CE_UTF8));
  }

  int n = 0;
  while (n < MG_MAX_HTTP_HEADERS && hm->headers[n].name.len > 0) {
    n++;
  }

  SEXP hvals = PROTECT(Rf_allocVector(STRSXP, n));
  SEXP hnames = PROTECT(Rf_allocVector(STRSXP, n));
  for (int i = 0; i < n; i++) {
    struct mg_http_header *h = &hm->headers[i];
    SET_STRING_ELT(hvals, i, Rf_mkCharLenCE(h->value.buf, (int) h->value.len, CE_UTF8));
    SET_STRING_ELT(hnames, i, Rf_mkCharLenCE(h->name.buf, (int) h->name.len, CE_UTF8));
  }
  Rf_setAttrib(hvals, R_NamesSymbol, hnames);

  const char *names[] = {"method", "path", "query", "headers", "body", "params", ""};
  SEXP req = PROTECT(Rf_mkNamed(VECSXP, names));
  SET_VECTOR_ELT(req, 0, mkstr(hm->method));
  SET_VECTOR_ELT(req, 1, mkstr(hm->uri));
  SET_VECTOR_ELT(req, 2, mkstr(hm->query));
  SET_VECTOR_ELT(req, 3, hvals);
  SET_VECTOR_ELT(req, 4, mkstr(hm->body));
  SET_VECTOR_ELT(req, 5, params);
  UNPROTECT(4);
  return req;
}

// mongoose's own status text helper is static, so keep a short list;
// an empty reason phrase is valid HTTP/1.1 for anything not listed
static const char *status_text(int status) {
  if (status == 200) return "OK";
  if (status == 201) return "Created";
  if (status == 202) return "Accepted";
  if (status == 204) return "No Content";
  if (status == 301) return "Moved Permanently";
  if (status == 302) return "Found";
  if (status == 304) return "Not Modified";
  if (status == 400) return "Bad Request";
  if (status == 401) return "Unauthorized";
  if (status == 403) return "Forbidden";
  if (status == 404) return "Not Found";
  if (status == 405) return "Method Not Allowed";
  if (status == 409) return "Conflict";
  if (status == 422) return "Unprocessable Content";
  if (status == 500) return "Internal Server Error";
  if (status == 503) return "Service Unavailable";
  return "";
}

// Binary-safe reply: mg_http_reply formats the body with printf, which stops
// at the first NUL byte, so write the head ourselves and mg_send the bytes
static void send_response(struct mg_connection *c, int status, const char *headers,
                          const void *body, size_t len) {
  mg_printf(c, "HTTP/1.1 %d %s\r\n%sContent-Length: %lu\r\n\r\n", status,
            status_text(status), headers, (unsigned long) len);
  mg_send(c, body, len);
  c->is_resp = 0;  // response complete: mongoose may parse the next request
}

typedef struct {
  struct mg_connection *c;
  struct mg_http_message *hm;
  const route_t *route;
  const struct mg_str *caps;
} request_t;

// Runs under R_ToplevelExec: an R error (or interrupt) anywhere in here
// lands back in ev_handler as FALSE instead of jumping out of mongoose.
// send_response is the last call, so a reply is never sent twice.
static void handle_request(void *data) {
  request_t *rq = (request_t *) data;

  // The R wrapper (wrap_handler) guarantees list(status, headers, body = raw)
  SEXP req = PROTECT(build_request(rq->hm, rq->caps, rq->route->n_params));
  SEXP call = PROTECT(Rf_lang2(rq->route->handler, req));
  SEXP res = PROTECT(Rf_eval(call, R_GlobalEnv));
  if (TYPEOF(res) != VECSXP || Rf_length(res) != 3 ||
      !Rf_isString(VECTOR_ELT(res, 1)) || TYPEOF(VECTOR_ELT(res, 2)) != RAWSXP) {
    Rf_error("invalid response");
  }

  int status = Rf_asInteger(VECTOR_ELT(res, 0));
  const char *headers = CHAR(STRING_ELT(VECTOR_ELT(res, 1), 0));
  SEXP body = VECTOR_ELT(res, 2);
  send_response(rq->c, status, headers, RAW(body), (size_t) XLENGTH(body));
  UNPROTECT(3);
}

typedef struct {
  server_t *srv;
  struct mg_connection *c;
  SEXP fn;     // R callback, wrapped by wrap_ws: fn(server, id, ...)
  int ev;      // MG_EV_WS_OPEN, MG_EV_WS_MSG or MG_EV_CLOSE
  void *data;  // the event's ev_data
} ws_event_t;

// Runs under R_ToplevelExec, like handle_request; return value ignored.
// Calls fn(server, id, arg), or fn(server, id) on close.
static void handle_ws_event(void *data) {
  ws_event_t *we = (ws_event_t *) data;
  SEXP id = PROTECT(Rf_ScalarReal((double) we->c->id));
  SEXP arg = R_NilValue;
  if (we->ev == MG_EV_WS_OPEN) {
    arg = build_request((struct mg_http_message *) we->data, NULL, 0);
  } else if (we->ev == MG_EV_WS_MSG) {
    struct mg_ws_message *wm = (struct mg_ws_message *) we->data;
    if ((wm->flags & 15) == WEBSOCKET_OP_TEXT) {
      arg = mkstr(wm->data);
    } else {
      arg = Rf_allocVector(RAWSXP, (R_xlen_t) wm->data.len);
      if (wm->data.len > 0) memcpy(RAW(arg), wm->data.buf, wm->data.len);
    }
  }
  PROTECT(arg);
  SEXP call = PROTECT(we->ev == MG_EV_CLOSE
                          ? Rf_lang3(we->fn, we->srv->self, id)
                          : Rf_lang4(we->fn, we->srv->self, id, arg));
  Rf_eval(call, R_GlobalEnv);
  UNPROTECT(3);
}

static void ws_event(server_t *srv, struct mg_connection *c, SEXP fn, int ev,
                     void *ev_data) {
  ws_event_t we = {srv, c, fn, ev, ev_data};
  R_ToplevelExec(handle_ws_event, &we);  // R prints the error, if any
}

void ev_handler(struct mg_connection *c, int ev, void *ev_data) {
  server_t *srv = (server_t *) c->fn_data;
  const websocket_t *ws = &srv->app.websocket;

  // only upgraded connections get these, which needs ws->path set
  if (ev == MG_EV_WS_OPEN) {
    ws_event(srv, c, ws->on_open, ev, ev_data);
    return;
  }
  if (ev == MG_EV_WS_MSG) {
    ws_event(srv, c, ws->on_message, ev, ev_data);
    return;
  }
  // every connection closes, only upgraded ones are reported
  if (ev == MG_EV_CLOSE) {
    if (c->is_websocket && !srv->stopping) {
      ws_event(srv, c, ws->on_close, ev, NULL);
    }
    return;
  }
  if (ev != MG_EV_HTTP_MSG) {
    return;
  }

  struct mg_http_message *hm = (struct mg_http_message *) ev_data;

  if (ws->path != NULL && mg_match(hm->uri, mg_str(ws->path), NULL)) {
    mg_ws_upgrade(c, hm, NULL);  // fires MG_EV_WS_OPEN on success
    return;
  }

  // mg_match writes one entry per * plus a terminator
  struct mg_str caps[MAX_PARAMS + 1];
  const route_t *route = find_route(&srv->app, hm, caps);
  if (route == NULL) {
    const static_t *st = &srv->app.static_files;
    if (st->root_dir != NULL && mg_match(hm->uri, mg_str(st->target), NULL)) {
      struct mg_http_serve_opts opts = {.root_dir = st->root_dir};
      mg_http_serve_dir(c, hm, &opts);
      return;
    }
    mg_http_reply(c, 404, "", "Not found\n");
    return;
  }

  request_t rq = {c, hm, route, caps};
  if (!R_ToplevelExec(handle_request, &rq)) {
    mg_http_reply(c, 500, "", "Internal server error\n");
  }
}
