using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using Accessibility;

public static class TodorbitWindowsAccessibility
{
    private const uint ClientObjectId = unchecked((uint)-4);
    private const int PushButton = 0x2b;
    private const int Unavailable = 1;
    private static readonly Guid AccessibleId = new Guid("618736e0-3c3d-11cf-810c-00aa00389b71");

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string className, string title);

    [DllImport("oleacc.dll")]
    private static extern int AccessibleObjectFromWindow(
        IntPtr window, uint objectId, ref Guid iid,
        [MarshalAs(UnmanagedType.Interface)] out IAccessible accessible);

    [DllImport("oleacc.dll")]
    private static extern int AccessibleChildren(
        IAccessible parent, int start, int count,
        [Out, MarshalAs(UnmanagedType.LPArray, ArraySubType = UnmanagedType.Struct)] object[] children,
        out int obtained);

    public static bool HasLabel(IntPtr window, uint process, string name)
    {
        return Find(window, process, (node, child) => Match(node, child, name, false));
    }

    public static bool InvokeButton(IntPtr window, uint process, string name)
    {
        return Find(window, process, (node, child) => Match(node, child, name, true));
    }

    public static void Describe(IntPtr window, uint process)
    {
        int count = 0;
        Find(window, process, (node, child) => {
            var label = node.get_accName(child);
            if (!String.IsNullOrEmpty(label))
            {
                Console.WriteLine(label.Substring(0, Math.Min(label.Length, 220)));
                count++;
            }
            return count >= 24;
        });
    }

    private static bool Find(IntPtr window, uint process, Func<IAccessible, object, bool> match)
    {
        var root = Root(window, process);
        if (root == null)
            return false;
        int remaining = 1024;
        return Visit(root, match, 0, ref remaining);
    }

    private static IAccessible Root(IntPtr window, uint process)
    {
        uint parentOwner;
        if (GetWindowThreadProcessId(window, out parentOwner) == 0 || parentOwner != process)
            return null;
        var view = FindWindowEx(window, IntPtr.Zero, "FLUTTERVIEW", null);
        uint owner;
        if (view == IntPtr.Zero || GetWindowThreadProcessId(view, out owner) == 0 || owner != process)
            return null;

        var iid = AccessibleId;
        IAccessible root;
        if (AccessibleObjectFromWindow(view, ClientObjectId, ref iid, out root) != 0 || root == null)
            return null;

        return root;
    }

    public sealed class Element
    {
        public string Path, Label, Action, Value;
        public int Role, State, X, Y, Width, Height;
    }

    private sealed class Node
    {
        public IAccessible Accessible;
        public object Child;
        public Element Data;
    }

    private static string ReadText(Func<string> read)
    {
        try { return read(); }
        catch (COMException) { return null; }
        catch (NotImplementedException) { return null; }
    }

    private static void Collect(IAccessible node, object child, string path,
        int depth, List<Node> results, ref int remaining, ref bool complete,
        bool includeValues)
    {
        if (depth >= 32 || remaining-- <= 0)
        {
            complete = false;
            return;
        }
        int x, y, width, height;
        node.accLocation(out x, out y, out width, out height, child);
        results.Add(new Node {
            Accessible = node, Child = child,
            Data = new Element {
                Path = path, Label = ReadText(() => node.get_accName(child)),
                Action = ReadText(() => node.get_accDefaultAction(child)),
                Value = includeValues ? ReadText(() => node.get_accValue(child)) : null,
                Role = (node.get_accRole(child) as int?) ?? 0,
                State = (node.get_accState(child) as int?) ?? 0,
                X = x, Y = y, Width = width, Height = height
            }
        });
        if (!Object.Equals(child, 0))
            return;
        int count = node.accChildCount;
        if (count == 0)
            return;
        var children = new object[Math.Min(count, 4096)];
        int obtained;
        if (AccessibleChildren(node, 0, children.Length, children, out obtained) < 0)
            throw new InvalidOperationException("MSAA could not enumerate children.");
        if (obtained != count)
            complete = false;
        for (int i = 0; i < obtained && remaining > 0; i++)
        {
            string next = path + "/" + i;
            var accessible = children[i] as IAccessible;
            if (accessible != null)
                Collect(accessible, 0, next, depth + 1, results, ref remaining, ref complete, includeValues);
            else if (children[i] is int)
                Collect(node, children[i], next, depth + 1, results, ref remaining, ref complete, includeValues);
            else
                complete = false;
        }
        if (remaining <= 0)
            complete = false;
    }

    public sealed class Observation
    {
        public bool Available, Complete;
        public int MatchCount;
        public Element[] Elements;
    }

    public static Observation Query(IntPtr window, uint process, string label,
        int role, string scope, string operation, bool includeValues, int limit)
    {
        var root = Root(window, process);
        if (root == null || root.accChildCount == 0)
            return new Observation { Available = false, Elements = new Element[0] };
        bool complete = true;
        var nodes = new List<Node>();
        int remaining = 4096;
        Collect(root, 0, "0", 0, nodes, ref remaining, ref complete, includeValues);
        if (!nodes.Exists(n => n.Data.Path != "0" && !String.IsNullOrEmpty(n.Data.Label)))
            return new Observation { Available = false, Elements = new Element[0] };
        var matches = nodes.FindAll(n =>
            (String.IsNullOrEmpty(scope) || n.Data.Path == scope || n.Data.Path.StartsWith(scope + "/", StringComparison.Ordinal)) &&
            (String.IsNullOrEmpty(label) || n.Data.Label == label) &&
            (role == 0 || n.Data.Role == role));
        if (operation == "invoke" && matches.Count > 0)
        {
            if (!complete || matches.Count != 1)
                throw new InvalidOperationException("Invocation requires one match in a complete tree.");
            var selected = matches[0];
            if ((String.IsNullOrEmpty(selected.Data.Action) && selected.Data.Role != PushButton) || (selected.Data.State & (Unavailable | 0x18000)) != 0)
                throw new InvalidOperationException("The matched control exposes no usable MSAA action.");
            selected.Accessible.accDoDefaultAction(selected.Child);
        }
        return new Observation {
            Available = true, Complete = complete, MatchCount = matches.Count,
            Elements = matches.GetRange(0, Math.Min(limit, matches.Count)).ConvertAll(n => n.Data).ToArray()
        };
    }

    private static bool Visit(IAccessible node, Func<IAccessible, object, bool> match, int depth, ref int remaining)
    {
        if (depth == 24 || remaining-- <= 0)
            return false;
        if (match(node, 0))
            return true;

        var children = new object[Math.Min(node.accChildCount, 256)];
        int obtained;
        if (children.Length == 0 || AccessibleChildren(node, 0, children.Length, children, out obtained) < 0)
            return false;
        for (int i = 0; i < obtained; i++)
        {
            var accessible = children[i] as IAccessible;
            if (accessible != null && Visit(accessible, match, depth + 1, ref remaining))
                return true;
            if (children[i] is int && match(node, children[i]))
                return true;
        }
        return false;
    }

    private static bool Match(IAccessible node, object child, string name, bool invoke)
    {
        if (!String.Equals(node.get_accName(child), name, StringComparison.Ordinal))
            return false;
        if (!invoke)
            return true;
        if (!Object.Equals(node.get_accRole(child), PushButton))
            return false;
        var state = node.get_accState(child);
        if (state is int && (((int)state & Unavailable) != 0))
            return false;
        node.accDoDefaultAction(child);
        return true;
    }
}
