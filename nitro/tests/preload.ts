// Read once when the credentials module loads, so set them before any test imports it.
process.env.NITRO_PUBLIC_ANILIST_CLIENT_ID = 'test-client'
process.env.NITRO_PUBLIC_MAL_CLIENT_ID = 'test-client'

import { createMemoryBindings, installHost, resetHostForTests } from '../src/host/install'

resetHostForTests()
installHost(createMemoryBindings())
