import "publish.just"

default: base-image

base-image output="json": (_publish "base" output)
