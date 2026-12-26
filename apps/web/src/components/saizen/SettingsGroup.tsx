import { cn } from '@/lib/utils'
import { Separator } from '@/components/ui/separator'

export function SettingsGroup({
  title,
  description,
  children,
  className
}: {
  title?: string
  description?: string
  children: React.ReactNode
  className?: string
}) {
  return (
    <section className={cn('space-y-1.5', className)}>
      {title ? <h2 className="text-section mb-2">{title}</h2> : null}
      {description ? <p className="text-meta leading-snug">{description}</p> : null}
      <div className="[&_button[data-slot=button]]:min-h-11 [&_input[type=range]]:min-h-11">
        {children}
      </div>
    </section>
  )
}

export function SettingsRow({
  label,
  hint,
  children,
  className,
  showSeparator = false
}: {
  label: string
  hint?: string
  children?: React.ReactNode
  className?: string
  showSeparator?: boolean
}) {
  return (
    <>
      {showSeparator ? <Separator /> : null}
      <div
        className={cn(
          'flex min-h-12 items-center justify-between gap-3 py-2',
          className
        )}
      >
        <div className="min-w-0 flex-1">
          <div className="text-[15px] font-medium">{label}</div>
          {hint ? (
            <div className="mt-0.5 break-words text-meta leading-snug text-muted-foreground [overflow-wrap:anywhere]">
              {hint}
            </div>
          ) : null}
        </div>
        {children ? <div className="shrink-0">{children}</div> : null}
      </div>
    </>
  )
}

export function PageHeader({
  title,
  description,
  action,
  dense = false,
  className
}: {
  title: string
  description?: React.ReactNode
  action?: React.ReactNode
  dense?: boolean
  className?: string
}) {
  return (
    <div
      className={cn(
        'flex items-start justify-between gap-3',
        dense ? 'mb-3' : 'mb-4',
        className
      )}
    >
      <div className="min-w-0">
        <h1 className="text-page-title">
          {title}
        </h1>
        {description ? (
          <div className="text-meta mt-1.5">{description}</div>
        ) : null}
      </div>
      {action}
    </div>
  )
}
