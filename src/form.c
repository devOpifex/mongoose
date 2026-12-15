#include <string.h>
#include "handler.h"

// mongoose does the parsing; this is glue turning its slices into R values.
// Each walks the body twice (count, then fill): R vectors need their length.

// multipart/form-data: field = "value", or for a file
// field = list(filename = "...", data = raw)
SEXP form_multipart_(SEXP body) {
  struct mg_str b = mg_str_n((const char *) RAW(body), XLENGTH(body));
  struct mg_http_part p;
  size_t ofs = 0;
  int n = 0;
  while ((ofs = mg_http_next_multipart(b, ofs, NULL)) > 0) n++;

  SEXP out = PROTECT(Rf_allocVector(VECSXP, n));
  SEXP names = PROTECT(Rf_allocVector(STRSXP, n));
  const char *file_names[] = {"filename", "data", ""};
  ofs = 0;
  for (int i = 0; i < n; i++) {
    ofs = mg_http_next_multipart(b, ofs, &p);
    SET_STRING_ELT(names, i, Rf_mkCharLenCE(p.name.buf, (int) p.name.len, CE_UTF8));
    if (p.filename.len == 0) {
      SET_VECTOR_ELT(out, i, mkstr(p.body));
      continue;
    }
    SEXP file = PROTECT(Rf_mkNamed(VECSXP, file_names));
    SET_VECTOR_ELT(file, 0, mkstr(p.filename));
    SEXP data = Rf_allocVector(RAWSXP, (R_xlen_t) p.body.len);
    SET_VECTOR_ELT(file, 1, data);
    if (p.body.len > 0) memcpy(RAW(data), p.body.buf, p.body.len);
    SET_VECTOR_ELT(out, i, file);
    UNPROTECT(1);
  }
  Rf_setAttrib(out, R_NamesSymbol, names);
  UNPROTECT(2);
  return out;
}

// Decoded is never longer than encoded: len + 1 leaves room for the NUL
static struct mg_str decode(struct mg_str s) {
  char *buf = R_alloc(s.len + 1, 1);
  int len = mg_url_decode(s.buf, s.len, buf, s.len + 1, 1);  // '+' -> ' '
  if (len < 0) Rf_error("invalid form encoding");
  return mg_str_n(buf, (size_t) len);
}

// application/x-www-form-urlencoded: a=1&b=2 -> list(a = "1", b = "2")
SEXP form_urlencoded_(SEXP body) {
  struct mg_str s = mg_str_n((const char *) RAW(body), XLENGTH(body));
  struct mg_str rest, pair, k, v;
  int n = 0;
  for (rest = s; mg_span(rest, &pair, &rest, '&');) n += pair.len > 0;

  SEXP out = PROTECT(Rf_allocVector(VECSXP, n));
  SEXP names = PROTECT(Rf_allocVector(STRSXP, n));
  int i = 0;
  for (rest = s; mg_span(rest, &pair, &rest, '&');) {
    if (pair.len == 0) continue;  // "a=1&&b=2"
    mg_span(pair, &k, &v, '=');   // no '=': empty value
    k = decode(k);
    SET_STRING_ELT(names, i, Rf_mkCharLenCE(k.buf, (int) k.len, CE_UTF8));
    SET_VECTOR_ELT(out, i++, mkstr(decode(v)));
  }
  Rf_setAttrib(out, R_NamesSymbol, names);
  UNPROTECT(2);
  return out;
}
