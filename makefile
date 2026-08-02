check: test
	r c

build:
	builder -profile prod

document: build
	r d

test: document
	r t

install: check
	r i
