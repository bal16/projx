//go:build tools

// tools.go pins tool dependencies for this project.
// Run `go mod tidy` to populate go.mod/go.sum, then install the needed tool:
//
//	go install golang.org/x/tools/cmd/goimports
//
// Or run `make install-tools` to install all development tooling.
package tools

import (
	_ "golang.org/x/tools/cmd/goimports"
)
