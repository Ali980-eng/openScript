import unittest

import agentAssistant


class AgentAssistantCatalogTests(unittest.TestCase):
    def test_module_entries_point_to_existing_models(self):
        entries = agentAssistant.get_tool_info(shell="powershell")
        modules = [entry for entry in entries if entry["kind"] == "module"]

        self.assertTrue(modules)
        for module in modules:
            self.assertTrue(module["path"].startswith("models/"))
            self.assertTrue((agentAssistant.PROJECT_ROOT / module["path"]).is_file())

    def test_script_entries_include_runnable_entry_points(self):
        entries = agentAssistant.get_tool_info(shell="powershell")
        paths = {
            entry["path"]
            for entry in entries
            if entry["kind"] == "script"
        }

        self.assertIn("script/autoDoc.ps1", paths)
        self.assertIn("script/build.ps1", paths)
        self.assertIn("script/staticCheck.ps1", paths)

    def test_name_filter_matches_script_path_case_insensitively(self):
        entries = agentAssistant.get_tool_info(
            shell="powershell",
            name="STATICCHECK.PS1",
        )

        self.assertEqual(["script/staticCheck.ps1"], [entry["path"] for entry in entries])

    def test_function_tool_declarations_use_current_script_paths(self):
        tools = agentAssistant.get_function_call_tools()
        module_tool = next(
            tool["function"]
            for tool in tools
            if tool["function"]["name"] == "invoke_open_script_module"
        )
        script_tool = next(
            tool["function"]
            for tool in tools
            if tool["function"]["name"] == "invoke_open_script_ps1"
        )

        self.assertIn("autoDoc", module_tool["parameters"]["properties"]["module"]["enum"])
        scripts = script_tool["parameters"]["properties"]["script"]["enum"]
        self.assertIn("script/autodoc.ps1", scripts)
        self.assertNotIn("script/.invoke-model.ps1", scripts)

    def test_invalid_shell_is_rejected(self):
        with self.assertRaises(ValueError):
            agentAssistant.get_tool_info(shell="unknown")


if __name__ == "__main__":
    unittest.main()
