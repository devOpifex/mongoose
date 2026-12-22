#include <string.h>
#include "handler.h"

// A :param must capture exactly one segment: /users/ does not match
// /users/:id, and /orgs/a/b/info does not match /orgs/:org/info (mg_match
// lets a * run past a / when more pattern follows it).
// This depends on the request, so it can't be checked in R up front.
static int params_ok(const route_t *r, const struct mg_str *caps) {
  for (int i = 0; i < r->n_params; i++) {
    if (caps[i].len == 0) return 0;
    if (memchr(caps[i].buf, '/', caps[i].len) != NULL) return 0;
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
SEXP mkstr(struct mg_str s) {
  SEXP ch = PROTECT(Rf_mkCharLenCE(s.buf, (int) s.len, CE_UTF8));
  SEXP out = Rf_ScalarString(ch);
  UNPROTECT(1);
  return out;
}

// req = list(method, path, query, headers = named chr, body = raw, params = chr,
// remote_addr = chr, remote_port = int);
// params are unnamed here, wrap_handler names them in R
// body is raw, not a string: it may hold NUL bytes (which mkCharLenCE errors
// on) or bytes that are not UTF-8 (uploads, protobuf, gzip, ...)
// remote_* is the socket's peer: the proxy, when behind one
static SEXP build_request(struct mg_connection *c, struct mg_http_message *hm,
                          const struct mg_str *caps, int n_params) {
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

  const char *names[] = {"method", "path", "query", "headers", "body", "params",
                         "remote_addr", "remote_port", ""};
  SEXP req = PROTECT(Rf_mkNamed(VECSXP, names));
  SET_VECTOR_ELT(req, 0, mkstr(hm->method));
  SET_VECTOR_ELT(req, 1, mkstr(hm->uri));
  SET_VECTOR_ELT(req, 2, mkstr(hm->query));
  SET_VECTOR_ELT(req, 3, hvals);
  SEXP body = PROTECT(Rf_allocVector(RAWSXP, (R_xlen_t) hm->body.len));
  if (hm->body.len > 0) memcpy(RAW(body), hm->body.buf, hm->body.len);
  SET_VECTOR_ELT(req, 4, body);
  UNPROTECT(1);
  SET_VECTOR_ELT(req, 5, params);
  char addr[64];
  mg_snprintf(addr, sizeof(addr), "%M", mg_print_ip, &c->rem);
  SET_VECTOR_ELT(req, 6, Rf_mkString(addr));
  // the port is in network byte order
  SET_VECTOR_ELT(req, 7, Rf_ScalarInteger((int) mg_ntohs(c->rem.port)));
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
  if (status == 413) return "Content Too Large";
  if (status == 422) return "Unprocessable Content";
  if (status == 500) return "Internal Server Error";
  if (status == 503) return "Service Unavailable";
  return "";
}

// Binary-safe reply: mg_http_reply formats the body with printf, which stops
// at the first NUL byte, so write the head ourselves and mg_send the bytes.
// headers is a named character vector, validated by the R Response class.
static void send_response(struct mg_connection *c, int status, SEXP headers,
                          const void *body, size_t len) {
  mg_printf(c, "HTTP/1.1 %d %s\r\n", status, status_text(status));
  SEXP names = Rf_getAttrib(headers, R_NamesSymbol);
  for (R_xlen_t i = 0; i < XLENGTH(headers); i++) {
    mg_printf(c, "%s: %s\r\n", Rf_translateCharUTF8(STRING_ELT(names, i)),
              Rf_translateCharUTF8(STRING_ELT(headers, i)));
  }
  mg_printf(c, "Content-Length: %lu\r\n\r\n", (unsigned long) len);
  mg_send(c, body, len);
  c->is_resp = 0;  // response complete: mongoose may parse the next request
}

// Validate an R Response and send it. The R wrapper (wrap_handler) guarantees
// a Response: its S7 properties are attributes, checked by the class
// validator. Re-check the types C relies on; Rf_error if they are wrong.
static void send_r_response(struct mg_connection *c, SEXP res) {
  SEXP status = Rf_getAttrib(res, Rf_install("status"));
  SEXP headers = Rf_getAttrib(res, Rf_install("headers"));
  SEXP body = Rf_getAttrib(res, Rf_install("body"));
  int is_str = TYPEOF(body) == STRSXP && XLENGTH(body) == 1 &&
               STRING_ELT(body, 0) != NA_STRING;
  if (TYPEOF(status) != INTSXP || XLENGTH(status) != 1 ||
      TYPEOF(headers) != STRSXP ||
      (XLENGTH(headers) > 0 && Rf_isNull(Rf_getAttrib(headers, R_NamesSymbol))) ||
      (!is_str && TYPEOF(body) != RAWSXP)) {
    Rf_error("invalid response");
  }

  // A string body is sent as UTF-8; R strings never hold a NUL, so strlen is
  // its full length
  const void *buf;
  size_t len;
  if (is_str) {
    buf = Rf_translateCharUTF8(STRING_ELT(body, 0));
    len = strlen((const char *) buf);
  } else {
    buf = RAW(body);
    len = (size_t) XLENGTH(body);
  }
  send_response(c, INTEGER(status)[0], headers, buf, len);
}

typedef struct {
  server_t *srv;
  struct mg_connection *c;
  struct mg_http_message *hm;
  const route_t *route;
  const struct mg_str *caps;
} request_t;

// Runs under R_ToplevelExec: an R error (or interrupt) anywhere in here
// lands back in ev_handler as FALSE instead of jumping out of mongoose.
// send_r_response is the last call, so a reply is never sent twice.
static void handle_request(void *data) {
  request_t *rq = (request_t *) data;
  struct mg_connection *c = rq->c;

  SEXP req = PROTECT(build_request(c, rq->hm, rq->caps, rq->route->n_params));
  SEXP id = PROTECT(Rf_ScalarReal((double) c->id));
  SEXP call = PROTECT(Rf_lang4(rq->route->handler, rq->srv->self, id, req));
  SEXP res = PROTECT(Rf_eval(call, R_GlobalEnv));

  if (Rf_isNull(res)) {
    // The handler returned a promise: wrap_handler replies later via
    // http_reply_. c->is_resp stays set, so mongoose holds any pipelined
    // request until then. hm is gone by then: note Connection: close now.
    struct mg_str *cc = mg_http_get_header(rq->hm, "Connection");
    c->data[0] = CONN_DEFERRED;
    if (cc != NULL && mg_strcasecmp(*cc, mg_str("close")) == 0) {
      c->data[0] |= CONN_CLOSE;
    }
  } else {
    send_r_response(c, res);
  }
  UNPROTECT(4);
}

// Send the deferred reply of connection `id`: res is a Response. TRUE if
// sent, FALSE if the client left in the meantime.
SEXP http_reply_(SEXP ptr, SEXP id, SEXP res) {
  server_t *srv = (server_t *) R_ExternalPtrAddr(ptr);
  if (srv == NULL) {
    return Rf_ScalarLogical(FALSE);  // server stopped while waiting
  }
  unsigned long want = (unsigned long) Rf_asReal(id);
  for (struct mg_connection *c = srv->mgr.conns; c != NULL; c = c->next) {
    if (c->id != want || c->is_closing || !(c->data[0] & CONN_DEFERRED)) {
      continue;
    }
    send_r_response(c, res);
    if (c->data[0] & CONN_CLOSE) c->is_draining = 1;
    c->data[0] = 0;
    return Rf_ScalarLogical(TRUE);
  }
  return Rf_ScalarLogical(FALSE);
}

// Is any reply still waiting on a promise?
int has_deferred(server_t *srv) {
  for (struct mg_connection *c = srv->mgr.conns; c != NULL; c = c->next) {
    if (c->data[0] & CONN_DEFERRED) return 1;
  }
  return 0;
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
    arg = build_request(we->c, (struct mg_http_message *) we->data, NULL, 0);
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

// Headers and websocket frame headers sit in the receive buffer too
#define RECV_SLACK 65536

void ev_handler(struct mg_connection *c, int ev, void *ev_data) {
  server_t *srv = (server_t *) c->fn_data;
  const websocket_t *ws = &srv->app.websocket;

  // Rejected (or closing) connections: drop whatever else the client sends
  if (ev == MG_EV_READ && c->is_draining) {
    c->recv.len = 0;
    return;
  }
  // Fallback for bodies with no Content-Length (chunked) and websocket messages:
  // mongoose's own cap is turned off at build time (MG_MAX_RECV_SIZE)
  if (ev == MG_EV_READ && c->recv.len > srv->app.max_body + RECV_SLACK) {
    mg_error(c, "max body size reached");
    return;
  }
  // Refuse before reading the body. Emptying recv also detaches mongoose's
  // HTTP parser from this connection, so it never fires MG_EV_HTTP_MSG.
  if (ev == MG_EV_HTTP_HDRS) {
    struct mg_http_message *hm = (struct mg_http_message *) ev_data;
    struct mg_str *cl = mg_http_get_header(hm, "Content-Length");
    uint64_t len = 0;
    if (cl != NULL && mg_str_to_num(*cl, 10, &len, sizeof(len)) &&
        len > srv->app.max_body) {
      mg_http_reply(c, 413, "Connection: close\r\n", "Content too large\n");
      c->recv.len = 0;
      c->is_draining = 1;
    }
    return;
  }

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
  // the not_found() handler runs like a route without :params
  route_t fallback = {"ALL", "", 0, srv->app.not_found};
  if (route == NULL) {
    for (int i = 0; i < srv->app.n_statics; i++) {
      const static_t *st = &srv->app.statics[i];
      if (mg_match(hm->uri, mg_str(st->target), NULL)) {
        struct mg_http_serve_opts opts = {.root_dir = st->root_dir};
        mg_http_serve_dir(c, hm, &opts);
        return;
      }
    }
    if (Rf_isNull(srv->app.not_found)) {
      mg_http_reply(c, 404, "", "Not found\n");
      return;
    }
    route = &fallback;
  }

  request_t rq = {srv, c, hm, route, caps};
  if (!R_ToplevelExec(handle_request, &rq)) {
    mg_http_reply(c, 500, "", "Internal server error\n");
  }
}
