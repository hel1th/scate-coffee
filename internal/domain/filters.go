package domain

import "time"

type Page struct {
	Limit      int
	Offset     int64
	Descending bool
}

type Period struct {
	From *time.Time
	To   *time.Time
}
