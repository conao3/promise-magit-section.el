## Makefile

all:

REPO_USER    := conao3
PACKAGE_NAME := promise-magit-section
REPO_NAME    := promise-magit-section.el

EMACS        ?= emacs
CASK         ?= cask
OFFLINE      ?= 0

ifeq ($(OFFLINE),1)
BATCH        := $(EMACS) -Q --batch
LINT_BATCH   := $(BATCH)
else
BATCH        := $(CASK) exec $(EMACS) -Q --batch
LINT_BATCH   := EMACS="$(EMACS)" $(CASK) emacs --batch
endif

EL           := $(PACKAGE_NAME).el

GIT_HOOKS    := pre-commit

##################################################

.PHONY: all git-hook help deps build lint test check clean

all: git-hook help

git-hook: $(GIT_HOOKS:%=.git/hooks/%)

.git/hooks/%: git-hooks/%
	cp -a $< $@

help:
	$(info )
	$(info Commands)
	$(info ========)
	$(info   - make          # Install git-hook to your local .git folder)
	$(info   - make build    # Compile Elisp files)
	$(info   - make check    # Build, lint, and test $(PACKAGE_NAME))
	$(info   - make check OFFLINE=1 # Use cached dependencies without Cask)
	$(info )
	$(info Cleaning)
	$(info ========)
	$(info   - make clean    # Clean compiled files)
	$(info )
	$(info This Makefile requires `cask` unless OFFLINE=1)
	$(info See https://github.com/$(REPO_USER)/$(REPO_NAME)#contribution)
	$(info )

##############################

deps:
ifneq ($(OFFLINE),1)
	EMACS="$(EMACS)" $(CASK) install
endif

build: deps
	$(BATCH) --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile $(EL)

lint: deps
	$(LINT_BATCH) -l package-lint \
	  --eval '(setq package-lint-batch-fail-on-warnings nil)' \
	  -f package-lint-batch-and-exit $(EL)
	$(BATCH) $(EL) -l checkdoc --eval " \
	  (progn (checkdoc-current-buffer t) \
	    (with-current-buffer checkdoc-diagnostic-buffer \
	      (goto-char (point-min)) \
	      (when (re-search-forward (caar checkdoc-output-error-regex-alist) nil t) \
	        (princ (buffer-string)) (kill-emacs 1))))"

test: build
	$(BATCH) -L . -l $(PACKAGE_NAME)-tests.el -f cort-test-run

check: lint test

clean:
	rm -rf $(EL:.el=.elc) .cask
