---@param dest Entity
---@param src Entity
return function(dest, src)
  dest:set_height(src:height())
  dest:set_facing(src:facing())
  dest:copy_visual_tree(src)

  local tests = {
    {
      dest:sprite(),
      dest:sprite():children()
    }
  }

  -- remove sprites that don't use parent or root shaders
  -- aiming to remove attachments such as barrier and charge sprites through this
  while true do
    local test = tests[#tests]

    if not test then
      break
    end

    local sprite = test[1]

    local remaining_children = test[2]

    while true do
      local child_i = #remaining_children
      local child = remaining_children[child_i]

      if not child then
        break
      end

      remaining_children[child_i] = nil

      if child:using_parent_shader() or child:using_root_shader() then
        tests[#tests + 1] = { child, child:children() }
        goto next_test
      end

      sprite:remove_node(child)
    end

    tests[#tests] = nil

    ::next_test::
  end
end
