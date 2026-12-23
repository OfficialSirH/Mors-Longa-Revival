--[[QUAT]]
do

    --- (2026-11-29) Components as the engine reads them (measured): missing ones and non-table arguments count as 0
    --- (a nil quaternion acts as all zeros). Used by the arithmetic versions below.
    function TdsuQuat4(q)
        if type(q) ~= "table" then return 0, 0, 0, 0 end
        return q[1] or 0, q[2] or 0, q[3] or 0, q[4] or 0
    end

    -- Quat to normalized dir.
    function QuatToDir(quat) return VecNormalize(TransformToParentPoint(Transform(Vec(0,0,0), quat), Vec(0,0,-1))) end

    -- Normalized dir to quat.
    function DirToQuat(dir) return QuatLookAt(Vec(0,0,0), dir) end

    -- Normalized dir of two positions.
    -- (2026-11-29, performance) plain arithmetic, one new table instead of two; a zero vector gives (0, 0, 1) like
    -- the engine's VecNormalize. Checked against the old version in game (500 cases: max difference 1.2e-7).
    function DirLookAt(eye, target)
        local x1, y1, z1 = TdsuQuat4(target)
        local x2, y2, z2 = TdsuQuat4(eye)
        local x, y, z = x1 - x2, y1 - y2, z1 - z2
        local l = math.sqrt(x * x + y * y + z * z)
        if l == 0 then return Vec(0, 0, 1) end
        return Vec(x / l, y / l, z / l)
    end

    -- Angle between two vectors.
    function VecAngle(a, b) return math.deg(math.acos(VecDot(a, b) / (VecLength(a) * VecLength(b)))) end

    -- (2026-11-29, performance) QuatToDir as plain arithmetic: the engine's Transform rotation normalizes the
    -- quaternion first (measured; a missing 4th component counts as 0), then (0, 0, -1) is rotated and normalized
    -- (a zero result gives (0, 0, 1) like VecNormalize). Returns 3 numbers, no table.
    local function quatFwd(q)
        local x, y, z, w = TdsuQuat4(q)
        local l = math.sqrt(x * x + y * y + z * z + w * w)
        if l > 0 then x, y, z, w = x / l, y / l, z / l, w / l end
        local dx, dy, dz = -2 * (w * y + x * z), 2 * (w * x - y * z), 2 * (x * x + y * y) - 1
        local m = math.sqrt(dx * dx + dy * dy + dz * dz)
        if m == 0 then return 0, 0, 1 end
        return dx / m, dy / m, dz / m
    end

    -- Angle between two vectors.
    -- (2026-11-29, performance) same result without the ~12 temporary tables per call (it also no longer leaks the
    -- globals av / bv, which nothing read). Checked against the old version in game: 1500 cases, max 0.00025 deg.
    function QuatAngle(a,b)
        local ax, ay, az = quatFwd(a)
        local bx, by, bz = quatFwd(b)
        return math.deg(math.acos((ax * bx + ay * by + az * bz)
            / (math.sqrt(ax * ax + ay * ay + az * az) * math.sqrt(bx * bx + by * by + bz * bz))))
    end

    function QuatLookUp() return DirToQuat(Vec(0, 1, 0)) end -- Quat facing world-up.
    function QuatLookDown() return DirToQuat(Vec(0, -1, 0)) end -- Quat facing world-down.

    function QuatTrLookUp(tr) return QuatLookAt(tr.pos, TransformToParentPoint(tr, Vec(0,1,0))) end -- Quat look above tr.
    function QuatTrLookDown(tr) return QuatLookAt(tr.pos, TransformToParentPoint(tr, Vec(0,-1,0))) end -- Quat look below tr.
    function QuatTrLookLeft(tr) return QuatLookAt(tr.pos, TransformToParentPoint(tr, Vec(-1,0,0))) end -- Quat look left of tr.
    function QuatTrLookRight(tr) return QuatLookAt(tr.pos, TransformToParentPoint(tr, Vec(1,0,0))) end -- Quat look right of tr.
    function QuatTrLookBack(tr) return QuatLookAt(tr.pos, TransformToParentPoint(tr, Vec(0,0,1))) end -- Quat look behind tr.

end


function IsAngleValid(origin, pos1, pos2, max_angle)
    return VecAngle(DirLookAt(origin, pos1), DirLookAt(origin, pos2)) < max_angle
end


--Source: Laz
--Shows how different 2 directions are. 100 if pointing in opposite directions
-- (2026-11-29, performance) the engine's QuatRotateVec of (0, 0, -50) written out (its matrix form, which does not
-- normalize the quaternion: measured), no temporary tables. Checked in game: 500 cases, max difference 4.5e-5.
function QuatDiff(QuatA, QuatB)
    local x, y, z, w = TdsuQuat4(QuatA)
    local ax, ay, az = -100 * (w * y + x * z), 100 * (w * x - y * z), 50 * (2 * (w * w + z * z) - 1)
    x, y, z, w = TdsuQuat4(QuatB)
    ax, ay, az = ax + 100 * (w * y + x * z), ay - 100 * (w * x - y * z), az - 50 * (2 * (w * w + z * z) - 1)
    return math.sqrt(ax * ax + ay * ay + az * az)
end




-- Source: OpenAi
function quat_to_dir(q)
    local dir_x = 2 * (q[1] * q[3] - q[4] * q[2])
    local dir_y = 2 * (q[2] * q[3] + q[4] * q[1])
    local dir_z = 1 - 2 * (q[1] * q[1] + q[2] * q[2])
    local magnitude = math.sqrt(dir_x * dir_x + dir_y * dir_y + dir_z * dir_z)
    return Vec(dir_x / magnitude, dir_y / magnitude, dir_z / magnitude)
end


-- Source: OpenAi
function dir_to_quat(dir)
    dir = VecNormalize(dir)
    local angle = math.acos(dir[3])
    local axis = VecNormalize(Vec(-dir[2], dir[1], 0))
    local s = math.sin(angle/2)
    local c = math.cos(angle/2)
    return Quat(c, axis[1]*s, axis[2]*s, axis[3]*s)
end


-- Source: OpenAi
function euler_to_dir(euler)
    local dir = VecNormalize(Vec(
        math.sin(euler[2]) * math.cos(euler[1]),
        math.sin(euler[1]),
        math.cos(euler[2]) * math.cos(euler[1])))
    return dir
end


-- Source: OpenAi
function dir_to_euler(dir)
    return Vec(math.asin(dir.y), math.atan2(dir.x, dir.z), 0)
end


-- Source: OpenAi
function vec_angle(v1, v2)
    local dotProduct = VecDot(v1, v2)
    local mag1 = VecLength(v1)
    local mag2 = VecLength(v2)
    local cosAngle = dotProduct / (mag1 * mag2)
    local angle = math.acos(cosAngle)
    return angle
end


-- Source: OpenAi
function quat_angle(q1, q2)
    local dir1 = quat_to_dir(q1)
    local dir2 = quat_to_dir(q2)
    local cosAngle = VecDot(dir1, dir2) / (VecLength(dir1) * VecLength(dir2))
    local angle = math.acos(cosAngle)
    return angle
end


--- Create a transform from two vectors.
---@param v1 any
---@param v2 any
---@return table tr Transform
function vecs_to_tr(v1, v2) return Transform(VecSub(v1, v2), QuatLookAt(v1, v2)) end
