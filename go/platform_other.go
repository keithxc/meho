//go:build !android

package main

func preparePlatformTunFD(fd int32) {}

func closePlatformTunFDOnEarlyError(fd int32) {}
