package webdav

import (
	"context"
	"encoding/xml"
	"net/http"
	"os"

	"golang.org/x/net/webdav"
)

// ignoreDeadPropsFS accepts PROPPATCH on every file and folder and stores nothing.
// Finder and Windows Explorer set properties (Win32 times, Finder info) while copying,
// and some treat a refused PROPPATCH as a failed copy. Nothing reads these properties
// back, so answering 200 for each one is enough.
type ignoreDeadPropsFS struct{ webdav.FileSystem }

func (fs ignoreDeadPropsFS) OpenFile(ctx context.Context, name string, flag int, perm os.FileMode) (webdav.File, error) {
	f, err := fs.FileSystem.OpenFile(ctx, name, flag, perm)
	if err != nil {
		return nil, err
	}
	return ignoreDeadPropsFile{f}, nil
}

type ignoreDeadPropsFile struct{ webdav.File }

func (ignoreDeadPropsFile) DeadProps() (map[xml.Name]webdav.Property, error) {
	return nil, nil
}

func (ignoreDeadPropsFile) Patch(patches []webdav.Proppatch) ([]webdav.Propstat, error) {
	ps := webdav.Propstat{Status: http.StatusOK}
	for _, patch := range patches {
		for _, p := range patch.Props {
			ps.Props = append(ps.Props, webdav.Property{XMLName: p.XMLName})
		}
	}
	return []webdav.Propstat{ps}, nil
}
