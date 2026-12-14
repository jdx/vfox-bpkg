-- Runs PostInstall on a tree whose symlinks lead outside the install directory once the
-- hook moves things, and checks that nothing out there changed.
-- Usage, from the repository root: lua tests/post_install.lua
local tmp = assert(io.popen("mktemp -d"):read("*l"))

local function sh(command)
    local ok = os.execute("cd '" .. tmp .. "' && " .. command)
    assert(ok == true or ok == 0, "command failed: " .. command)
end

local function read(path)
    local file = assert(io.open(tmp .. "/" .. path))
    local content = file:read("*a")
    file:close()
    return content
end

local function write(path, content)
    local file = assert(io.open(tmp .. "/" .. path, "w"))
    file:write(content)
    file:close()
end

package.preload["cmd"] = function()
    return {
        exec = function(command)
            local ok = os.execute(command)
            assert(ok == true or ok == 0, "command failed: " .. command)
        end,
    }
end
PLUGIN = {}
dofile("hooks/post_install.lua")

local root = "installs/bpkg/1.1.3"
local function install()
    PLUGIN:PostInstall({ sdkInfo = { bpkg = { path = tmp .. "/" .. root, version = "1.1.3" } } })
end

-- A normal tarball
sh("mkdir -p " .. root .. "/lib/install")
write(root .. "/bpkg.sh", "#!/bin/sh\n")
write(root .. "/lib/install/install.sh", "#!/bin/sh\n")
sh("ln -s bpkg.sh " .. root .. "/bpkg")
install()
sh(
    "test -x "
        .. root
        .. "/bin/bpkg.sh && test -x "
        .. root
        .. "/bin/bpkg && test -x "
        .. root
        .. "/bin/lib/install/install.sh"
)

-- The archive's `lib` link stays inside the install directory until it moves to `bin/`,
-- and `bin/bpkg.sh` is a link already where the script is copied to
sh("rm -rf " .. root .. " && mkdir -p " .. root .. "/bpkg-1.1.3 " .. root .. "/bin")
sh("ln -s .. " .. root .. "/bin/q && ln -s q/../.. " .. root .. "/bpkg-1.1.3/lib")
sh("ln -s lib/sentinel " .. root .. "/bin/bpkg.sh")
write(root .. "/bpkg-1.1.3/bpkg.sh", "replaced")
write("installs/sentinel", "original")
sh("chmod 600 installs/sentinel")
pcall(install)
assert(read("installs/sentinel") == "original", "wrote outside the install directory")
sh("test ! -x installs/sentinel")

-- Each of these plants one link that leads to `outside` in an otherwise normal tree. `root` is
-- three directories below the one holding `outside`, and `bin/` is a fourth. A link the hook
-- moves into `bin/` is written to lead outside from there.
local hostile = {
    ["`bin` is a link"] = "ln -s ../../../outside " .. root .. "/bin",
    ["a script in `bin` is a link"] = "mkdir "
        .. root
        .. "/bin && ln -s ../../../../outside/sentinel "
        .. root
        .. "/bin/bpkg",
    ["`bpkg.sh` is a link"] = "ln -sf ../../../../outside/sentinel " .. root .. "/bpkg.sh",
    ["a link inside `lib`"] = "ln -s ../../../../../../outside/sentinel " .. root .. "/lib/install/linked.sh",
}
for name, plant in pairs(hostile) do
    sh("rm -rf installs outside && mkdir -p " .. root .. "/lib/install outside")
    write(root .. "/bpkg.sh", "#!/bin/sh\n")
    write(root .. "/bpkg", "#!/bin/sh\n")
    write("outside/sentinel", "original")
    sh("chmod 600 outside/sentinel")
    sh(plant)
    pcall(install)
    assert(read("outside/sentinel") == "original", name .. ": wrote outside the install directory")
    sh("test ! -x outside/sentinel")
    sh('test "$(ls outside)" = sentinel')
end

-- The directory the files are taken from is a link: nothing is moved out of where it leads
sh("rm -rf installs outside && mkdir -p " .. root .. " outside/lib")
write("outside/bpkg.sh", "original")
sh("ln -s ../../../outside " .. root .. "/bpkg-1.1.3")
assert(not pcall(install), "a linked source directory was accepted")
assert(read("outside/bpkg.sh") == "original")
sh("test -d outside/lib")

os.execute("rm -rf '" .. tmp .. "'")
print("ok")
