import { createMemoryBindings, installHost, resetHostForTests } from '../src/host/install'

resetHostForTests()
installHost(createMemoryBindings())
