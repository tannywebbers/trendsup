/**
 * react-router-dom compatibility layer.
 *
 * The imported TikSwap codebase was written for react-router-dom; this project
 * uses TanStack Router. This shim maps the small API surface the app uses
 * (Link, NavLink, Navigate, Outlet, useParams, useLocation, useNavigate,
 * useSearchParams) onto TanStack equivalents so imported pages work unchanged.
 */
import { useCallback, useMemo, forwardRef, type ReactNode } from "react";
import {
  Link as TanLink,
  Navigate as TanNavigate,
  Outlet,
  useLocation as useTanLocation,
  useParams as useTanParams,
  useNavigate as useTanNavigate,
  useSearch,
  useRouterState,
} from "@tanstack/react-router";

export { Link as TanLinkInternal, Outlet };

export type NavLinkProps = {
  to?: string;
  end?: boolean;
  className?: string | ((ctx: { isActive: boolean; isPending: boolean }) => string);
  children?: ReactNode;
  onClick?: (e: React.MouseEvent<HTMLAnchorElement>) => void;
  target?: string;
  rel?: string;
  title?: string;
  "aria-label"?: string;
};

/**
 * History state must be JSON-serializable; react-router callers pass rich
 * objects (e.g. the whole location) that can contain circular references.
 * Anything unserializable is dropped.
 */
function toHistoryState(state: unknown): unknown {
  if (state === undefined || state === null) return undefined;
  try {
    return JSON.parse(
      JSON.stringify(state, (_k, v) => (typeof v === "function" ? undefined : v)),
    );
  } catch {
    return undefined;
  }
}

export function useLocation() {
  const location = useTanLocation() as any;
  return useMemo(
    () => ({
      pathname: location.pathname as string,
      search: location.search as unknown as string,
      hash: location.hash as string,
      state: location.state as unknown,
      key: (location.key as string | undefined) ?? "",
    }),
    [location.pathname, location.search, location.hash, location.state, location.key],
  );
}

export const Link = forwardRef<HTMLAnchorElement, any>(function Link(
  { to, ...rest },
  ref,
) {
  return <TanLink to={(to ?? ".") as never} {...rest} ref={ref} />;
});

export const NavLink = forwardRef<HTMLAnchorElement, any>(function NavLink(
  { to, className, ...rest },
  ref,
) {
  const pathname = useRouterState({ select: (s) => s.location.pathname });
  const isActive = to === "/" ? pathname === "/" : pathname.startsWith(to ?? "");
  const cls =
    typeof className === "function" ? className({ isActive, isPending: false }) : className;
  return <TanLink to={(to ?? ".") as never} className={cls} {...rest} ref={ref} />;
});

export function Navigate(props: any) {
  return (
    <TanNavigate
      to={props.to as never}
      replace={props.replace}
      state={toHistoryState(props.state) as never}
    />
  );
}

export function useParams<T = Record<string, string>>(): T {
  return useTanParams({ strict: false }) as unknown as T;
}

/**
 * Accepts a path string, a number delta (history navigation), or TanStack
 * NavigateOptions, matching react-router's useNavigate signature.
 */
export function useNavigate() {
  const navigate = useTanNavigate();
  return useCallback(
    (to: string | number | any, opts?: { replace?: boolean; state?: unknown }) => {
      if (typeof to === "number") {
        if (to < 0) window.history.go(to);
        return;
      }
      if (typeof to === "string") {
        void navigate({
          to: to as never,
          replace: opts?.replace,
          state: toHistoryState(opts?.state) as never,
        });
        return;
      }
      void navigate(to);
    },
    [navigate],
  );
}

export function useSearchParams(): [
  URLSearchParams,
  (
    next: URLSearchParams | Record<string, string> | ((prev: URLSearchParams) => URLSearchParams),
    opts?: { replace?: boolean },
  ) => void,
] {
  const location = useLocation();
  const navigate = useTanNavigate();
  const searchParams = useMemo(
    () => new URLSearchParams((location.search ?? "") as string),
    [location.search],
  );
  const setSearchParams = useCallback(
    (
      next:
        | URLSearchParams
        | Record<string, string>
        | ((prev: URLSearchParams) => URLSearchParams),
      opts?: { replace?: boolean },
    ) => {
      const init = typeof next === "function" ? next(searchParams) : next;
      const merged = init instanceof URLSearchParams ? init : new URLSearchParams(init);
      void navigate({
        to: "." as never,
        search: Object.fromEntries(merged.entries()) as never,
        replace: opts?.replace ?? true,
      });
    },
    [navigate, searchParams],
  );
  return [searchParams, setSearchParams];
}
